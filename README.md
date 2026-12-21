<p align="center"><img src="packaging/macos/icon.png" width="128" alt="Watchpost icon"></p>

# Watchpost

> [!Warning]
> Watchpost is beta software that is actively being developed, USE AT YOUR OWN RISK.

A native macOS RSS reader. Read your feeds and search across every article, completely locally.

## features

- **Reading**: opening an article fetches the page and shows just the article, with ads, cookie banners, author boxes and page clutter removed. Sites that block downloads are loaded in a hidden browser instead. Light and dark themes, reader font, text size and article width are adjustable.
- **Search**: search all downloaded articles by keywords like `security android iphone`, or by exact phrase like `"zero day"`. Searches can be saved to the sidebar.
- **Sidebar**: feeds with unread counts, grouped into folders by dragging. Smart views for Starred, Today, Unread and a daily Digest. Refresh one feed or all at once, and rename feeds.
- **Per-feed options**: notifications for new articles and always loading the full page.
- **Articles**: star, mark read or unread, mark everything above or below as read, mute words, copy a clean link without tracking parameters, and copy an article as Markdown.
- **Keyboard**: `j` `k` move, `m` toggle read, `s` star, `o` open in browser, `u` unread-only filter, `r` refresh, `space` next unread, `/` search.
- **Settings**: a searchable settings window, or edit `settings.json` directly.
- **OPML**: import and export your feeds, including folders.

## build

Watchpost is a SwiftUI app and needs Xcode installed to build locally.

```
./build.sh
open Watchpost.app
```

`build.sh` signs the app with your Apple Development certificate if one is in your keychain, otherwise ad-hoc.
Run the tests with `swift test`.

## data

Your data lives in `~/Library/Application Support/Watchpost/watchpost.db`. On first launch an existing database from the Go version (`~/.local/share/openrss/openrss.db`) is copied there. If the database is damaged it is moved aside and a fresh one is started, and a backup is made before any upgrade.

## license

MIT, see [LICENSE](LICENSE).
