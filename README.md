<h1 align="center">Norvek Media</h1>
<h3 align="center">Windows media client for Plex, based on Moonfin</h3>

<p align="center">
  <img src="assets/icons/app_icon.png" width="128" alt="Norvek Media icon" />
</p>

[![License](https://img.shields.io/github/license/NorvekStudio/Norvek-Media.svg)](LICENSE)
[![Release](https://img.shields.io/github/v/release/NorvekStudio/Norvek-Media)](https://github.com/NorvekStudio/Norvek-Media/releases)

Norvek Media is a Windows client for Plex. It is a GPL-3.0 fork of [Moonfin](https://github.com/Moonfin-Client/Moonfin-Core), kept in step with Moonfin updates, and published by Norvek Studio. It is not an official Moonfin or Plex app.

The current Windows release is built for Plex libraries, in-app playback, and the official Plex Watch Together feature.

## Download

Get the latest Windows installer from the [Releases page](https://github.com/NorvekStudio/Norvek-Media/releases):

- `Norvek-Media_Windows_v3.2.0.exe`

Run the installer, then open **Norvek Media**. Sign in with your Plex account and pick your server.

## Plex Watch Together

Norvek Media uses official Plex Watch Together, the same sessions used by the Plex apps. Friends can join from Norvek Media or from an official Plex app.

1. Sign in to Plex.
2. Open a movie, show, season, or episode and choose **Watch Together**. You can also open **Watch Together** from Home or the navigation bar.
3. Invite Plex friends and start the session.
4. When a friend starts a session, Norvek Media shows an invite. Choose **Join** to watch together.

Playback stays in sync through Plex Watch Together. Everyone in the session needs access to the same Plex server and title.

## Features

- Plex sign-in and library browsing
- In-app playback for movies and TV
- Official Plex Watch Together, including invites and joining a friend's session
- The Moonfin player, libraries, and settings, rebranded as Norvek Media

Jellyfin, Emby, and Silo support from Moonfin is still in the source. The published Windows build is aimed at Plex.

## Building

Flutter stable is required, along with Visual Studio for Windows.

```bash
git clone https://github.com/NorvekStudio/Norvek-Media.git
cd Norvek-Media
flutter pub get
flutter build windows
```

The Windows packaging script is `build-windows.ps1`. It produces `Norvek-Media_Windows_v<version>.exe`.

## Credits

Norvek Media is based on [Moonfin](https://github.com/Moonfin-Client/Moonfin-Core). Moonfin is built on the work of the Jellyfin project and the Moonfin contributors.

## License

Norvek Media is free software under the GNU General Public License, version 3 or later. See [LICENSE](LICENSE).

Norvek Media is an independent project. It is not affiliated with Moonfin, Plex, Jellyfin, or Emby.
