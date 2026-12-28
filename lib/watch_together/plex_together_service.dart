import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:playback_core/playback_core.dart';
import 'package:server_core/server_core.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../auth/models/user.dart';
import '../auth/repositories/server_repository.dart';
import '../auth/repositories/session_repository.dart';
import '../auth/repositories/user_repository.dart';
import '../auth/store/authentication_store.dart';
import '../data/models/aggregated_item.dart';
import 'plex_together_api.dart';
import 'plex_together_models.dart';

class PlexTogetherService extends ChangeNotifier {
  PlexTogetherService(this._playback);

  final PlaybackManager _playback;
  PlexTogetherApi? _api;
  String? _apiToken;
  WebSocketChannel? _socket;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _pollTimer;
  Timer? _syncTimer;
  final _seenRoomIds = <String>{};
  final _alerts = StreamController<PlexTogetherRoom>.broadcast();
  bool _roomsPrimed = false;
  bool _syncLocal = false;
  int? _numericUserId;
  bool _applyingRemote = false;
  Map<String, dynamic>? _lastPing;
  bool? _lastPaused;
  double? _lastPosition;
  PlexTogetherPlaystate? _pendingRemote;

  List<PlexTogetherRoom> rooms = const [];
  List<PlexTogetherUser> friends = const [];
  PlexTogetherRoom? room;
  PlexTogetherRoom? pendingInvite;
  AggregatedItem? pendingItem;
  final sessionUsers = <String, PlexTogetherUser>{};
  bool connected = false;
  bool ready = false;
  bool hosting = false;
  String? error;

  Stream<PlexTogetherRoom> get alerts => _alerts.stream;

  bool get inRoom => room != null;

  PlexTogetherApi? _ensureApi() {
    final getIt = GetIt.instance;
    if (!getIt.isRegistered<MediaServerClient>() ||
        !getIt.isRegistered<DeviceInfo>() ||
        !getIt.isRegistered<UserRepository>()) {
      return null;
    }
    final client = getIt<MediaServerClient>();
    if (client.serverType != ServerType.plex) return null;
    final user = getIt<UserRepository>().currentUser;
    final token = user is PrivateUser
        ? (user.plexToken ?? user.accessToken)
        : client.accessToken;
    if (token == null || token.isEmpty) return null;
    if (_api != null && _apiToken == token) return _api;
    _apiToken = token;
    return _api = PlexTogetherApi(
      token: token,
      deviceInfo: getIt<DeviceInfo>(),
    );
  }

  String _username() {
    final getIt = GetIt.instance;
    final device = getIt<DeviceInfo>();
    return jsonEncode({
      'deviceIdentifier': device.id,
      'deviceName': 'Norvek Media',
      'userID': '${_numericUserId ?? ''}',
    });
  }

  Future<int> _localUserId() async {
    final cached = _numericUserId;
    if (cached != null && cached > 0) return cached;
    final id = await _ensureApi()?.accountId();
    if (id != null && id > 0) _numericUserId = id;
    return _numericUserId ?? 0;
  }

  bool isHostRoom(PlexTogetherRoom room) {
    final hostId = room.host?.id ?? 0;
    final self = _numericUserId ?? 0;
    return hostId != 0 && self != 0 && hostId == self;
  }

  Future<void> refresh() async {
    final api = _ensureApi();
    if (api == null) return;
    try {
      final selfId = await _localUserId();
      rooms = await api.listRooms();
      friends = api.withoutSelf(await api.listFriends(), selfId);
      error = null;
      _collectInvites();
      notifyListeners();
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  void startPolling() {
    if (_pollTimer != null) {
      unawaited(refresh());
      return;
    }
    unawaited(refresh());
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(refresh());
    });
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _collectInvites() {
    final currentIds = rooms.map((room) => room.id).toSet();
    if (!_roomsPrimed) {
      _seenRoomIds
        ..clear()
        ..addAll(currentIds);
      _roomsPrimed = true;
      return;
    }
    for (final next in rooms) {
      if (_seenRoomIds.contains(next.id)) continue;
      _seenRoomIds.add(next.id);
      if (room?.id == next.id || isHostRoom(next)) continue;
      pendingInvite ??= next;
      _alerts.add(next);
    }
    _seenRoomIds.removeWhere((id) => !currentIds.contains(id));
    if (pendingInvite != null && !currentIds.contains(pendingInvite!.id)) {
      pendingInvite = null;
    }
  }

  Future<void> onSessionChanged() async {
    stopPolling();
    await leaveSession();
    _api = null;
    _apiToken = null;
    rooms = const [];
    friends = const [];
    pendingInvite = null;
    pendingItem = null;
    error = null;
    _seenRoomIds.clear();
    _roomsPrimed = false;
    _numericUserId = null;
    notifyListeners();
    if (_ensureApi() != null) startPolling();
  }

  void dismissInvite() {
    pendingInvite = null;
    notifyListeners();
  }

  Future<PlexTogetherRoom> createRoom(
    AggregatedItem item,
    List<int> friendIds,
  ) async {
    final api = _ensureApi();
    if (api == null) {
      throw StateError('Sign in to Plex before starting Watch Together.');
    }
    if (friendIds.isEmpty) {
      throw StateError('Invite at least one Plex friend.');
    }
    final client = GetIt.instance<MediaServerClient>();
    final info = await client.systemApi.getSystemInfo();
    final machineId = '${info['Id'] ?? ''}';
    if (machineId.isEmpty) {
      throw StateError('Could not read this Plex server id.');
    }
    final title = item.seriesName != null && item.seriesName!.isNotEmpty
        ? '${item.seriesName} · ${item.name}'
        : item.name;
    final created = await api.createRoom(
      sourceUri: plexTogetherSourceUri(machineId, item.id),
      title: title,
      userIds: friendIds,
    );
    pendingItem = item;
    await joinRoom(created.id);
    return created;
  }

  Future<void> joinRoom(String roomId) async {
    final api = _ensureApi();
    if (api == null) {
      throw StateError('Sign in to Plex before joining Watch Together.');
    }
    await leaveSession();
    await _localUserId();
    final next = await api.getRoom(roomId);
    final source = parsePlexTogetherSource(next.sourceUri);
    if (source == null) {
      throw StateError('This Watch Together title is not available.');
    }
    await _ensureServer(source.machineId);
    if (_playback.state.duration != Duration.zero ||
        _playback.state.isPlaying ||
        _playback.state.isPaused) {
      await _playback.stop();
    }
    room = next;
    hosting = isHostRoom(next);
    ready = false;
    sessionUsers.clear();
    pendingInvite = null;
    try {
      await _connect(next);
    } catch (e) {
      await leaveSession();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> _ensureServer(String machineId) async {
    final getIt = GetIt.instance;
    final client = getIt<MediaServerClient>();
    final info = await client.systemApi.getSystemInfo();
    if ('${info['Id'] ?? ''}' == machineId) return;
    if (!getIt.isRegistered<ServerRepository>() ||
        !getIt.isRegistered<AuthenticationStore>() ||
        !getIt.isRegistered<SessionRepository>()) {
      throw StateError(
        'This Watch Together session is on a different Plex server.',
      );
    }
    final server = getIt<ServerRepository>().getServer(machineId);
    if (server == null) {
      throw StateError(
        'This Watch Together session is on a Plex server that is not signed in.',
      );
    }
    final users = getIt<AuthenticationStore>().getUsers(server.id)
      ..sort((a, b) => b.lastUsed.compareTo(a.lastUsed));
    final currentId = getIt<SessionRepository>().activeUserId;
    final user = users.where((item) => item.id == currentId).firstOrNull ??
        users.firstOrNull;
    if (user == null) {
      throw StateError(
        'Sign in to that Plex server before joining Watch Together.',
      );
    }
    final switched = await getIt<SessionRepository>().switchCurrentSession(
      serverId: server.id,
      userId: user.id,
    );
    if (!switched) {
      throw StateError('Could not switch to the Watch Together Plex server.');
    }
    final nextClient = getIt<MediaServerClient>();
    final nextInfo = await nextClient.systemApi.getSystemInfo();
    if ('${nextInfo['Id'] ?? ''}' != machineId) {
      throw StateError(
        'This Watch Together session is on a different Plex server.',
      );
    }
  }

  Future<AggregatedItem> loadRoomItem() async {
    final current = room;
    final source = parsePlexTogetherSource(current?.sourceUri);
    if (current == null || source == null) {
      throw StateError('No Watch Together title is selected.');
    }
    final client = GetIt.instance<MediaServerClient>();
    final raw = await client.itemsApi.getItem(source.ratingKey);
    final serverId =
        GetIt.instance<SessionRepository>().activeServerId ?? source.machineId;
    return AggregatedItem(
      id: '${raw['Id'] ?? source.ratingKey}',
      serverId: serverId,
      rawData: raw,
    );
  }

  Future<void> _connect(PlexTogetherRoom next) async {
    if (next.syncplayHost.isEmpty || next.syncplayPort == 0) {
      throw StateError('Watch Together did not return a sync server.');
    }
    final uri = Uri.parse('wss://${next.syncplayHost}:${next.syncplayPort}/ws');
    final socket = WebSocketChannel.connect(uri);
    _socket = socket;
    await socket.ready.timeout(const Duration(seconds: 12));
    final hello = Completer<void>();
    _socketSub = socket.stream.listen(
      (event) {
        Map<String, dynamic>? message;
        try {
          final decoded = jsonDecode('$event');
          if (decoded is Map<String, dynamic>) message = decoded;
          if (decoded is Map) message = Map<String, dynamic>.from(decoded);
        } catch (_) {
          return;
        }
        if (message == null) return;
        _handle(message);
        if (message['Hello'] != null && !hello.isCompleted) {
          _send({
            'Set': {
              'file': {
                'name': jsonEncode({
                  'uri': next.sourceUri,
                  'ads': {'playing': false},
                }),
              },
            },
          });
          hello.complete();
        }
      },
      onError: (Object e) {
        if (!hello.isCompleted) hello.completeError(e);
        connected = false;
        notifyListeners();
      },
      onDone: () {
        connected = false;
        if (!hello.isCompleted) {
          hello.completeError(
            StateError('Watch Together connection closed.'),
          );
        }
        notifyListeners();
      },
    );
    _send({
      'Hello': {
        'room': {'name': next.id},
        'username': _username(),
        'version': '1.6.4',
      },
    });
    await hello.future.timeout(const Duration(seconds: 12));
    connected = true;
    notifyListeners();
  }

  void _handle(Map<String, dynamic> message) {
    if (message['List'] is Map && room != null) {
      final roomUsers = (message['List'] as Map)[room!.id];
      if (roomUsers is Map) {
        for (final entry in roomUsers.entries) {
          _upsert('${entry.key}', entry.value is Map ? Map<String, dynamic>.from(entry.value as Map) : const {});
        }
      }
    }
    if (message['Set'] is Map) {
      final set = Map<String, dynamic>.from(message['Set'] as Map);
      if (set['ready'] is Map) {
        final readyMap = Map<String, dynamic>.from(set['ready'] as Map);
        _upsert('${readyMap['username'] ?? ''}', {
          'isReady': readyMap['isReady'] == true,
        });
      }
      if (set['user'] is Map) {
        final users = Map<String, dynamic>.from(set['user'] as Map);
        if (users.isNotEmpty) {
          final first = users.entries.first;
          _upsert(
            first.key,
            first.value is Map
                ? Map<String, dynamic>.from(first.value as Map)
                : const {},
          );
        }
      }
    }
    if (message['State'] is Map) {
      final state = Map<String, dynamic>.from(message['State'] as Map);
      if (state['ping'] is Map) {
        _lastPing = Map<String, dynamic>.from(state['ping'] as Map);
      }
      if (state['playstate'] is Map) {
        final playstate = Map<String, dynamic>.from(state['playstate'] as Map);
        final setBy = '${playstate['setBy'] ?? ''}'.replaceAll(RegExp(r'_+$'), '');
        final self = _username().replaceAll(RegExp(r'_+$'), '');
        if (setBy.isEmpty || setBy != self) {
          unawaited(
            applyRemote(
              PlexTogetherPlaystate(
                paused: playstate['paused'] == true,
                position: (playstate['position'] as num?)?.toDouble() ?? 0,
                doSeek: playstate['doSeek'] == true,
              ),
            ),
          );
        }
      }
    }
    notifyListeners();
  }

  void _upsert(String name, Map<String, dynamic> info) {
    Map<String, dynamic> parsed = {};
    try {
      final decoded = jsonDecode(name.replaceAll(RegExp(r'_+$'), ''));
      if (decoded is Map) parsed = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    final key = '${parsed['deviceIdentifier'] ?? name}';
    final current = sessionUsers[key];
    sessionUsers[key] = PlexTogetherUser(
      id: int.tryParse('${parsed['userID'] ?? current?.id ?? 0}') ?? 0,
      title: current?.title ?? '${parsed['deviceName'] ?? 'Plex'}',
      deviceName: '${parsed['deviceName'] ?? current?.deviceName ?? 'Plex'}',
      deviceIdentifier: '${parsed['deviceIdentifier'] ?? current?.deviceIdentifier ?? ''}',
      isReady: info['isReady'] as bool? ?? current?.isReady ?? false,
      position: (info['position'] as num?)?.toDouble() ?? current?.position ?? 0,
    );
  }

  Future<void> applyRemote(PlexTogetherPlaystate playstate) async {
    if (!_syncLocal) {
      _pendingRemote = playstate;
      return;
    }
    _applyingRemote = true;
    try {
      if (playstate.doSeek) {
        await _playback.seekTo(
          Duration(milliseconds: (playstate.position * 1000).round()),
        );
      }
      if (playstate.paused) {
        await _playback.pause();
      } else {
        await _playback.resume();
      }
    } finally {
      _applyingRemote = false;
    }
  }

  Future<void> applyPendingRemote() async {
    final pending = _pendingRemote;
    _pendingRemote = null;
    if (pending == null) return;
    _applyingRemote = true;
    try {
      if (pending.doSeek) {
        await _playback.seekTo(
          Duration(milliseconds: (pending.position * 1000).round()),
        );
      }
      if (pending.paused) {
        await _playback.pause();
      } else {
        await _playback.resume();
      }
    } finally {
      _applyingRemote = false;
    }
  }

  void setReady(bool isReady) {
    ready = isReady;
    if (isReady) _beginLocalSync();
    _send({
      'Set': {
        'ready': {'isReady': isReady},
      },
    });
    notifyListeners();
  }

  void _beginLocalSync() {
    if (_syncLocal) return;
    _syncLocal = true;
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _broadcastLocalState();
    });
  }

  void _broadcastLocalState() {
    if (!connected || !_syncLocal || _applyingRemote) return;
    final paused = _playback.state.isPaused;
    final position = _playback.state.position.inMilliseconds / 1000;
    final pausedChanged = _lastPaused != paused;
    final seeked =
        _lastPosition != null && (position - _lastPosition!).abs() > 1.5;
    if (!pausedChanged && !seeked && _lastPaused != null) {
      _lastPosition = position;
      return;
    }
    _lastPaused = paused;
    _lastPosition = position;
    _send({
      'State': {
        'ping': {
          'latencyCalculation': _lastPing?['latencyCalculation'],
          'clientLatencyCalculation': DateTime.now().millisecondsSinceEpoch / 1000,
          'clientRtt': 0,
        },
        'playstate': {
          'paused': paused,
          'position': position,
          'doSeek': seeked,
        },
      },
    });
  }

  void _send(Map<String, dynamic> payload) {
    _socket?.sink.add(jsonEncode(payload));
  }

  Future<void> leaveSession({bool deleteIfHost = false}) async {
    _syncTimer?.cancel();
    _syncTimer = null;
    await _socketSub?.cancel();
    _socketSub = null;
    await _socket?.sink.close();
    _socket = null;
    final current = room;
    final shouldDelete =
        deleteIfHost && current != null && (hosting || isHostRoom(current));
    room = null;
    connected = false;
    ready = false;
    hosting = false;
    _syncLocal = false;
    sessionUsers.clear();
    _lastPaused = null;
    _lastPosition = null;
    _pendingRemote = null;
    if (shouldDelete) {
      try {
        await _ensureApi()?.deleteRoom(current.id);
      } catch (_) {}
    }
    notifyListeners();
  }
}
