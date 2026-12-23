<p align="center"><img src="packaging/macos/icon.png" width="128" alt="Watchpost icon"></p>

<h1 align="center">Watchpost</h1>

> [!Warning]
> Watchpost is beta software that is actively being developed, USE AT YOUR OWN RISK.

A native macOS RSS reader. Read your feeds and search across every article, completely locally.

## features

- **Reading**: opening an article fetches the page and shows just the article, with ads, cookie banners, author boxes and page clutter removed. Sites that block downloads are loaded in a hidden browser instead. Light and dark themes, reader font, text size and article width are adjustable.
- **Search**: search the downloaded articles in the current feed, folder or smart view by keywords like `security android iphone` (any of them), by exact phrase like `"zero day"`, with `+` to require every word (`android+cve`) and a leading `-` to exclude one (`-windows`). Narrow it with `feed:name`, `after:2026-12-01` or `after:30d`, `before:`, and `is:unread`, `is:read` or `is:starred`, for example `android+cve after:30d is:unread`. Words match from the start, titles count more than text, and typos are corrected when nothing matches. Searches can be saved to the sidebar.
- **Sidebar**: feeds with unread counts, grouped into folders by dragging. Smart views for Alerts, Starred, Today, Unread and a daily Digest, where each feed's section can be collapsed. Refresh one feed or all at once, and rename feeds.
- **Alerts**: Alert Words in Settings (comma separated, `+` joins words that must all appear) flag new articles from any feed in the Alerts inbox and send one notification. Muted Words use the same syntax.
- **Read from a URL**: ⇧⌘O (File > Read Article from URL) opens any page in the reader and keeps it under Saved Pages.
- **Translation**: articles that are not in English get a Translate button that translates them on the device (macOS 15 or later).
- **Per-feed options**: notifications for new articles and always loading the full page.
- **Articles**: star, mark read or unread, mark everything above or below as read, mute words, copy a clean link without tracking parameters, and copy an article as Markdown.
- **Keyboard**: `j` `k` move, `m` toggle read, `s` star, `o` open in browser, `u` unread-only filter, `r` refresh, `space` next unread, `/` or ⌘F search, ⌘R refresh, ⌘\ toggle the sidebar.
- **Settings**: a searchable settings window, or edit `settings.json` directly.
- **OPML**: import and export your feeds, including folders.
- **AI tools**: a built-in read-only MCP server lets an AI assistant search and read your articles, see [AI tools](#ai-tools).

## build

Watchpost is a SwiftUI app and needs Xcode installed to build locally.

```
./build.sh
open Watchpost.app
```

`build.sh` signs the app with your Apple Development certificate if one is in your keychain, otherwise ad-hoc.
Run the tests with `swift test`. The tests under `Tests/WatchpostTests/Live` need network or sample files and only run when their environment variables are set, for example `LIVE_FEEDS=feeds.txt LIVE_FEEDS_REPORT=out.tsv swift test --filter LiveFeedsTests`; the variables are listed at the top of each file.

## ai tools

The app includes `watchpost-mcp`, a small read-only [MCP](https://modelcontextprotocol.io) server that works on the same local database, so an AI assistant can answer questions like "how many CVEs did my feeds mention about Android this month?". It never changes your data, and the articles it returns go to whichever assistant you connect it to.

```
claude mcp add watchpost -- /Applications/Watchpost.app/Contents/MacOS/watchpost-mcp
```

For Claude Desktop, add this to `~/Library/Application Support/Claude/claude_desktop_config.json`:

```
{"mcpServers": {"watchpost": {"command": "/Applications/Watchpost.app/Contents/MacOS/watchpost-mcp"}}}
```

When building from source, use `Watchpost.app/Contents/MacOS/watchpost-mcp` in your build folder. Set `WATCHPOST_DB` to use another database file. All tools are marked read-only.

- `search`: the same query language as the app, including the operators above. With no words it lists the newest matching articles, and `sort: newest` puts articles with the word in the title before ones that only mention it, flagged by `in_title`. The same story from several feeds is shown once.
- `read`: the text of up to 10 articles by id, optionally with excerpts around a regular expression.
- `count`: unique matches of a regular expression across the matching articles, such as CVE ids (`CVE-\d{4}-\d{4,}`), with how many stories mention each.

## data

Your data lives in `~/Library/Application Support/Watchpost/watchpost.db`. On first launch an existing database from the Go version (`~/.local/share/openrss/openrss.db`) is copied there. If the database is damaged it is moved aside and a fresh one is started, and a backup is made before any upgrade.

## license

MIT, see [LICENSE](LICENSE).
