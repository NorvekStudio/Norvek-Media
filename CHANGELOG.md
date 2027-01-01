# Changelog

Norvek Media is a GPL-3.0 fork of [Moonfin](https://github.com/Moonfin-Client/Moonfin-Core).
This file records the Norvek changes on top of Moonfin 3.2.0.

## 3.2.3 — 2027-01-01

Author: QuirkyCarlos  
Source: https://github.com/NorvekStudio/Norvek-Media

- Watch Together now keeps answering the Plex sync server, so pause, play, and skip reach the other person.
- When the Plex server stops playback, Norvek Media stops and shows the server's message.
- Playback errors now show the error message instead of leaving a black screen.

## 3.2.1 — 2026-12-28

Author: QuirkyCarlos  
Source: https://github.com/NorvekStudio/Norvek-Media

- New Norvek Media logo, lockup, splash, and Windows icon.
- README now uses `assets/images/logo_and_text.png`.
- Remaining in-app Moonfin labels changed to Norvek Media, including the close prompt.
- About and update links now point at NorvekStudio/Norvek-Media.
- Windows launch no longer restores fullscreen, so minimise and maximise stay available.
- The exit confirmation now shows the Norvek Media logo and name.
- The Windows installer desktop and Start Menu shortcuts use the new Norvek Media icon.
- GitHub Windows builds look for the Norvek Media installer names.

## 3.2.0 — 2026-12-28

Author: QuirkyCarlos  
Source: https://github.com/NorvekStudio/Moonfin-Core

### Upstream sync

- Merged 95 newer commits from [Moonfin-Client/Moonfin-Core](https://github.com/Moonfin-Client/Moonfin-Core) `main`.
- Kept the Norvek Media rebrand and Plex Watch Together on top of those updates.
- Regenerated localization files so the new Moonfin translations and the Norvek Media name both stay in the app.

### Norvek changes

Commit: `e3fb2c18d`

### Added

- `NOTICE` — Norvek Media / Norvek Studio notice, Moonfin credit, GPL-3.0, and source URL.
- `lib/watch_together/plex_together_models.dart` — Plex Watch Together room, user, and playstate models.
- `lib/watch_together/plex_together_api.dart` — official Plex Watch Together API: rooms, invites, friends, and numeric Plex account id.
- `lib/watch_together/plex_together_service.dart` — room polling, invite alerts, Syncplay websocket, and playback sync.
- `lib/ui/screens/watch_party/plex_watch_together_screen.dart` — create, invite, join, and leave UI for Plex Watch Together.
- Watch Together navigation for signed-in Plex servers, including Home, sidebar, top bar, and bottom nav.
- Invite banner when a Plex friend starts a Watch Together session.
- **Watch Together** on series, season, episode, and movie pages for Plex.
- About screen line: `Based on Moonfin, GPL-3.0`.

### Replaced

- App name **Moonfin** → **Norvek Media** in the Windows window title, client name, English UI strings, and matching localization files.
- Windows product metadata in `windows/runner/Runner.rc`: company **Norvek Studio**, product **Norvek Media**.
- App icons: `assets/icons/app_icon.png`, `assets/images/logo_and_text.png`, `windows/runner/resources/app_icon.ico`.
- Windows installer branding in `build-windows.ps1`:
  - app name Moonfin → Norvek Media
  - publisher Moonfin → Norvek Studio
  - install folder `Moonfin` → `Norvek Media`
  - installer file `Moonfin_Windows_v*.exe` → `Norvek-Media_Windows_v*.exe`
  - Moonfin AppId → a separate Norvek Media AppId, so this installer does not upgrade an existing Moonfin install
- Update checks: Moonfin GitHub releases → `NorvekStudio/Moonfin-Core` releases.
- About links for source, issues, and license: Moonfin-Client/Moonfin-Core → NorvekStudio/Moonfin-Core.
- Plex Watch Parties path: Moonfin Moonbase / Watch Parties → official Plex Watch Together (`together.plex.tv` and Syncplay). Jellyfin, Emby, and Silo party screens are unchanged.
- Plex detail action **Watch with group** → **Watch Together**, and it now appears without Jellyfin SyncPlay.

### Unchanged on purpose

- The Windows binary is still `moonfin.exe`. Flutter and the current installer still launch that file.
- The URL scheme is still `moonfin://`. Only the scheme description changed to Norvek Media.
- Dart package name is still `moonfin`.
- Moonfin theme names, player, local artwork cache, and non-Plex Watch Party code remain.
- Discord, privacy policy, and support links still point at upstream Moonfin, and About labels the support link as upstream Moonfin.
- Microsoft Store / MSIX metadata is still Moonfin.

### Where to look

| Area | Files |
| --- | --- |
| Branding | `windows/runner/main.cpp`, `windows/runner/Runner.rc`, `lib/di/injection.dart`, `lib/l10n/`, `pubspec.yaml`, `assets/` |
| Installer | `build-windows.ps1`, `.gitignore` |
| Updates and About | `lib/data/services/app_update_service.dart`, `lib/ui/screens/settings/panel/about_category_screen.dart` |
| Plex Watch Together | `lib/watch_together/`, `lib/ui/screens/watch_party/plex_watch_together_screen.dart`, `lib/ui/screens/watch_party/watch_together_route.dart` |
| App wiring | `lib/app.dart`, `lib/di/modules/app_module.dart`, `lib/di/modules/playback_module.dart`, `lib/ui/screens/home/home_screen.dart` |
| Title page button | `lib/ui/screens/detail/detail_buttons.dart`, `lib/ui/screens/detail/item_detail/detail_action_buttons.dart` |
