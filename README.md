<p align="center"><img src="packaging/macos/icon.png" width="128" alt="Watchpost icon"></p>

<h1 align="center">Watchpost</h1>

> [!Warning]
> Watchpost is beta software that is actively being developed, USE AT YOUR OWN RISK.

A native macOS RSS reader. Read your feeds and search across every article, completely locally.

## features

- **Reading**: opening an article fetches the page and shows just the article, with ads, cookie banners, author boxes and page clutter removed. Sites that block downloads are loaded in a hidden browser instead. Light and dark themes, reader font, text size and article width are adjustable.
- **Search**: search the downloaded articles in the current feed, folder or smart view by keywords like `security android iphone` (any of them), by exact phrase like `"zero day"`, with `+` to require every word (`android+cve`) and a leading `-` to exclude one (`-windows`). Words match from the start, titles count more than text, and typos are corrected when nothing matches. Searches can be saved to the sidebar.
- **Sidebar**: feeds with unread counts, grouped into folders by dragging. Smart views for Alerts, Starred, Today, Unread and a daily Digest, where each feed's section can be collapsed. Refresh one feed or all at once, and rename feeds.
- **Alerts**: Alert Words in Settings (comma separated, `+` joins words that must all appear) flag new articles from any feed in the Alerts inbox and send one notification. Muted Words use the same syntax.
- **Read from a URL**: ⇧⌘O (File > Read Article from URL) opens any page in the reader and keeps it under Saved Pages.
- **Translation**: articles that are not in English get a Translate button that translates them on the device (macOS 15 or later).
- **Per-feed options**: notifications for new articles and always loading the full page.
- **Articles**: star, mark read or unread, mark everything above or below as read, mute words, copy a clean link without tracking parameters, and copy an article as Markdown.
- **Keyboard**: `j` `k` move, `m` toggle read, `s` star, `o` open in browser, `u` unread-only filter, `r` refresh, `space` next unread, `/` or ⌘F search, ⌘R refresh, ⌘\ toggle the sidebar.
- **Settings**: a searchable settings window, or edit `settings.json` directly.
- **OPML**: import and export your feeds, including folders.

## build

Watchpost is a SwiftUI app and needs Xcode installed to build locally.

```
./build.sh
open Watchpost.app
```

`build.sh` signs the app with your Apple Development certificate if one is in your keychain, otherwise ad-hoc.
Run the tests with `swift test`. The tests under `Tests/WatchpostTests/Live` need network or sample files and only run when their environment variables are set, for example `LIVE_FEEDS=feeds.txt LIVE_FEEDS_REPORT=out.tsv swift test --filter LiveFeedsTests`; the variables are listed at the top of each file.

## data

Your data lives in `~/Library/Application Support/Watchpost/watchpost.db`. On first launch an existing database from the Go version (`~/.local/share/openrss/openrss.db`) is copied there. If the database is damaged it is moved aside and a fresh one is started, and a backup is made before any upgrade.

## license

MIT, see [LICENSE](LICENSE).
