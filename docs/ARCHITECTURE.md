# Architecture

Kite (the project's original name, Embark, is still on the Xcode project) is a SwiftUI app for
macOS 26. Its interface talks to web pages only through `Engine/BrowserEngine.swift`, so the same
views run on three engines:

- **Kite's Chromium** (what releases ship): a Chromium fork kept as patches in the separate
  kite-core repository (not public yet), whose `KiteUI` library
  compiles this repository's `Models/`, `Store/` and `Views/` and runs them inside Chrome's window.
- **CEF** (`EmbarkChromium` scheme, `Engine/CEF/`): the earlier Chromium engine.
- **WebKit** (`Embark` scheme): needs no downloads, the quickest way to work on the interface.

```
Views ──► BrowserStore (spaces, profiles, favorites, tabs; saved as JSON)
  │
  └──► PagePool ──► BrowserEngine ──► Kite's Chromium | CEFEngine | WebKitEngine
```

Logic that needs a test goes in `Models/`: the `EmbarkTests` target compiles only `Models/` and
`Tests/` (see `project.yml`).

## Concepts

- **Profile:** its own cookies, logins, cache and history on disk.
- **Space:** a name, a theme, one profile, its own favorites and tabs. Switching space switches
  account.
- **Favorites** behave like apps: opening one reuses its page.
- **PagePool** keeps one live page per tab so switching is instant; `Models/TabSleep.swift`
  decides which pages sleep.
