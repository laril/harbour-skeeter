# Harbour Skeeter

A Bluesky client for Sailfish OS.

## Status

**MVP Implementation Complete** - Core features implemented, ready for testing.

See [docs/PLAN.md](docs/PLAN.md) for technical analysis and implementation status.

## Features (MVP)

- [x] Login with handle + app password
- [x] Home timeline (Following feed)
- [x] Notifications
- [x] View post threads
- [x] Create text posts (300 chars)
- [x] Like, repost, reply
- [x] View profiles
- [x] View images (full-screen with pinch zoom)
- [x] Link preview cards
- [x] Quote post display
- [x] Pull-to-refresh
- [x] Auto-load more on scroll

## Requirements

- Sailfish OS 4.0+
- Bluesky account with app password

## Getting an App Password

1. Go to [bsky.app](https://bsky.app) or use the Bluesky mobile app
2. Navigate to Settings > App Passwords
3. Create a new app password
4. Use this password (not your main password) to login

## Building

```bash
# Requires Sailfish SDK
sfdk build
```

## Project Structure

```
qml/
├── harbour-skeeter.qml     # App entry point
├── lib/
│   ├── API.js              # Session/state management
│   ├── Bluesky.js          # XRPC client, JWT auth
│   └── Worker.js           # Data parsing, facets→HTML
├── pages/
│   ├── LoginPage.qml       # Login screen
│   ├── MainPage.qml        # Home/Notifications tabs
│   ├── ConversationPage.qml # Thread view
│   ├── ProfilePage.qml     # User profile
│   ├── ComposePage.qml     # Post composer
│   ├── SettingsPage.qml    # App settings
│   └── components/
│       ├── VisualContainer.qml # Post display
│       ├── MediaBlock.qml      # Image grid
│       ├── MediaFullScreen.qml # Full-screen viewer
│       ├── MyList.qml          # Timeline list
│       └── NavigationPanel.qml # Tab navigation
└── cover/
    └── CoverPage.qml       # App cover
```

## Related Projects

- [harbour-tooter](https://github.com/poetaster/harbour-tooter) - Mastodon client for Sailfish OS (template/inspiration)

## License

GPL-3.0

## Contributing

See [docs/PLAN.md](docs/PLAN.md) for technical details and roadmap.
