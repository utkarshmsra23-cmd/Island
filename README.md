# Island — Dynamic Notch & Desktop Companion for macOS

A lightweight, zero-dependency native macOS utility built in **SwiftUI** and **AppKit** that transforms the MacBook notch into an interactive frosted-glass hub for media controls, time-synced lyrics, incoming call alerts, focus sessions, and desktop companions.

## Features
- **Universal Now Playing & Live Lyrics:** YouTube (Chrome, Arc, Brave, Edge, Safari), Spotify, and Apple Music with automatic `.lrc` lyric caching in `~/Music/Lyrics/`.
- **Interactive Notch & Desktop Pets:** 6 built-in shaded companions plus custom `.gif`/`.png` sprite support in `~/Pictures/IslandPets/`.
- **Pomodoro Focus Timer & Screen Playtime:** Companion jumps onto a click-through desktop overlay on timer completion with instant `Esc` recall via Carbon `RegisterEventHotKey`.
- **Universal Call & Mic HUD:** CoreAudio mic activity + incoming call detection for WhatsApp, FaceTime, Google Meet, Zoom, and Discord.
- **Notch Utilities:** Camera mirror/snapshot, stopwatch, AirDrop drop-zone, clipboard history, and IOKit battery monitor.

## Quick Start
```bash
cd Island/files
bash build.sh
```

## License
MIT License — see `LICENSE`.
