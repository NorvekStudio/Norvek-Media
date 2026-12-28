import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

import 'plex_together_models.dart';

class PlexTogetherApi {
  PlexTogetherApi({
    required this.token,
    required this.deviceInfo,
    Dio? dio,
  }) : _dio = dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 12),
               receiveTimeout: const Duration(seconds: 20),
               headers: {'Accept': 'application/json'},
             ),
           );

  final String token;
  final DeviceInfo deviceInfo;
  final Dio _dio;

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'X-Plex-Token': token,
    'X-Plex-Product': deviceInfo.appName,
    'X-Plex-Version': deviceInfo.appVersion,
    'X-Plex-Client-Identifier': deviceInfo.id,
    'X-Plex-Device-Name': deviceInfo.name,
    'X-Plex-Platform': 'Windows',
  };

  Future<List<PlexTogetherRoom>> listRooms() async {
    final data = await _together('/rooms');
    final rooms = data is List
        ? data
        : (data is Map && data['rooms'] is List ? data['rooms'] as List : const []);
    return rooms
        .whereType<Map>()
        .map((room) => _room(Map<String, dynamic>.from(room)))
        .whereType<PlexTogetherRoom>()
        .toList();
  }

  Future<PlexTogetherRoom> getRoom(String roomId) async {
    final data = await _together('/rooms/$roomId');
    final raw = data is Map && data['room'] is Map ? data['room'] : data;
    final room = raw is Map ? _room(Map<String, dynamic>.from(raw)) : null;
    if (room == null) {
      throw StateError('Watch Together room $roomId was not found.');
    }
    return room;
  }

  Future<PlexTogetherRoom> createRoom({
    required String sourceUri,
    required String title,
    required List<int> userIds,
  }) async {
    try {
      final data = await _together(
        '/rooms',
        method: 'POST',
        body: {'sourceUri': sourceUri, 'title': title, 'users': userIds},
      );
      final raw = data is Map && data['room'] is Map ? data['room'] : data;
      final room = raw is Map ? _room(Map<String, dynamic>.from(raw)) : null;
      if (room != null) return room;
    } catch (_) {
      // Official clients sometimes send full user objects instead of ids.
    }
    final friends = await listFriends();
    final users = userIds.map((id) {
      final friend = friends.where((user) => user.id == id).firstOrNull;
      return friend == null
          ? {'id': id}
          : {'id': friend.id, 'title': friend.title, 'thumb': friend.thumb};
    }).toList();
    final data = await _together(
      '/rooms',
      method: 'POST',
      body: {'sourceUri': sourceUri, 'title': title, 'users': users},
    );
    final raw = data is Map && data['room'] is Map ? data['room'] : data;
    final room = raw is Map ? _room(Map<String, dynamic>.from(raw)) : null;
    if (room == null) {
      throw StateError('Plex did not create the Watch Together room.');
    }
    return room;
  }

  Future<void> invite(String roomId, List<int> userIds) async {
    try {
      await _together(
        '/rooms/$roomId/invite',
        method: 'POST',
        body: {'users': userIds},
      );
    } catch (_) {
      final friends = await listFriends();
      final users = userIds.map((id) {
        final friend = friends.where((user) => user.id == id).firstOrNull;
        return friend == null
            ? {'id': id}
            : {'id': friend.id, 'title': friend.title, 'thumb': friend.thumb};
      }).toList();
      await _together(
        '/rooms/$roomId/invite',
        method: 'POST',
        body: {'users': users},
      );
    }
  }

  Future<void> deleteRoom(String roomId) async {
    await _together('/rooms/$roomId', method: 'DELETE');
  }

  Future<int?> accountId() async {
    final response = await _dio.get<dynamic>(
      'https://plex.tv/api/v2/user',
      options: Options(headers: _headers),
    );
    final data = _decode(response.data);
    if (data is! Map) return null;
    return int.tryParse('${data['id'] ?? ''}');
  }

  Future<List<PlexTogetherUser>> listFriends() async {
    final friends = <PlexTogetherUser>[];
    try {
      final response = await _dio.post<dynamic>(
        'https://community.plex.tv/api',
        data: {
          'query':
              'query GetAllFriends { allFriendsV2 { user { id idRaw username displayName avatar } } }',
        },
        options: Options(headers: {..._headers, 'Content-Type': 'application/json'}),
      );
      final rows = response.data is Map
          ? (((response.data as Map)['data'] as Map?)?['allFriendsV2'] as List? ??
                const [])
          : const [];
      for (final row in rows) {
        if (row is! Map) continue;
        final user = row['user'];
        if (user is! Map) continue;
        final id = int.tryParse('${user['idRaw'] ?? user['id'] ?? ''}');
        if (id == null || id <= 0) continue;
        friends.add(
          PlexTogetherUser(
            id: id,
            title: '${user['displayName'] ?? user['username'] ?? 'User $id'}',
            username: '${user['username'] ?? ''}',
            thumb: '${user['avatar'] ?? ''}',
          ),
        );
      }
    } catch (_) {
      // Fall through to the legacy users endpoint.
    }
    if (friends.isEmpty) {
      final response = await _dio.get<String>(
        'https://plex.tv/api/users/',
        options: Options(
          headers: {..._headers, 'Accept': 'application/xml'},
          responseType: ResponseType.plain,
        ),
      );
      friends.addAll(_parseXmlUsers(response.data ?? ''));
    }
    final seen = <int>{};
    return friends.where((friend) => seen.add(friend.id)).toList();
  }

  List<PlexTogetherUser> withoutSelf(
    List<PlexTogetherUser> friends,
    int selfId,
  ) {
    if (selfId <= 0) return friends;
    return friends.where((friend) => friend.id != selfId).toList();
  }

  Future<dynamic> _together(
    String path, {
    String method = 'GET',
    Object? body,
  }) async {
    final response = await _dio.request<dynamic>(
      'https://together.plex.tv$path',
      data: body,
      options: Options(
        method: method,
        headers: {
          ..._headers,
          if (body != null) 'Content-Type': 'application/json',
        },
      ),
    );
    return _decode(response.data);
  }

  dynamic _decode(dynamic data) {
    if (data is! String || data.isEmpty) return data;
    try {
      return jsonDecode(data);
    } catch (_) {
      return data;
    }
  }

  PlexTogetherRoom? _room(Map<String, dynamic> room) {
    final id = '${room['id'] ?? ''}';
    if (id.isEmpty) return null;
    final users = <PlexTogetherUser>[];
    final rawUsers = room['users'];
    for (final user in rawUsers is List ? rawUsers : const []) {
      if (user is! Map) continue;
      final userId = int.tryParse('${user['id'] ?? ''}');
      if (userId == null) continue;
      users.add(
        PlexTogetherUser(
          id: userId,
          title: '${user['title'] ?? user['username'] ?? 'User $userId'}',
          username: '${user['username'] ?? ''}',
          thumb: '${user['thumb'] ?? ''}',
        ),
      );
    }
    return PlexTogetherRoom(
      id: id,
      title: '${room['title'] ?? 'Watch Together'}',
      sourceUri: '${room['sourceUri'] ?? room['source'] ?? ''}',
      syncplayHost: '${room['syncplayHost'] ?? ''}',
      syncplayPort: int.tryParse('${room['syncplayPort'] ?? 0}') ?? 0,
      users: users,
    );
  }

  List<PlexTogetherUser> _parseXmlUsers(String xml) {
    final users = <PlexTogetherUser>[];
    for (final match in RegExp(r'<User\b([^>]*)/?>').allMatches(xml)) {
      final attrs = <String, String>{};
      for (final attr in RegExp(r'(\w+)="([^"]*)"').allMatches(match.group(1)!)) {
        attrs[attr.group(1)!] = attr.group(2)!;
      }
      final id = int.tryParse(attrs['id'] ?? '');
      if (id == null) continue;
      users.add(
        PlexTogetherUser(
          id: id,
          title: attrs['title'] ?? attrs['username'] ?? 'User $id',
          username: attrs['username'] ?? attrs['title'] ?? '',
          thumb: attrs['thumb'] ?? '',
        ),
      );
    }
    return users;
  }
}
