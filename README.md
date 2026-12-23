<p align="center"><img src="packaging/macos/icon.png" width="128" alt="Watchpost icon"></p>

<h1 align="center">Watchpost</h1>

> [!Warning]
> Watchpost is beta software and still changing. Use it at your own risk.

A native Mac RSS reader. Your feeds and articles stay on your Mac, and you can search all of them.

## What it does

- **Reader**: open an article and Watchpost fetches the page and shows only the article, without ads, cookie banners or author boxes. Sites that block downloads load in a hidden browser instead. You can change the theme, font, text size and article width.
- **Search**: type words to find articles in the current feed, folder or view. Use quotes for an exact phrase, `+` when every word must appear (`android+cve`) and `-` to leave a word out (`-windows`). Words match from the start, titles count more than body text, and small typos get corrected. You can save a search to the sidebar.
- **Search filters**: add `feed:name`, `author:name`, `site:example.com`, `title:word`, `after:2026-12-01` (or `after:30d`), `before:`, and `is:unread`, `is:read` or `is:starred`. For example: `android+cve after:30d is:unread`.
- **Sidebar**: feeds with unread counts. Drag feeds into folders. Smart views for Alerts, Starred, Today, Unread and a daily Digest.
- **Alerts**: add alert words in Settings and new articles that match show up in the Alerts view, with one notification. Muted words work the same way.
- **Read from a URL**: ⇧⌘O opens any web page in the reader and keeps it under Saved Pages.
- **Translation**: articles that aren't in English get a Translate button. It runs on your Mac (macOS 15 or later).
- **Articles**: star, mark read or unread, copy a clean link without tracking, or copy the article as Markdown.
- **Keyboard**: `j` and `k` to move, `m` read or unread, `s` star, `o` open in browser, `u` unread only, `r` refresh, `space` next unread, `/` search, ⌘\ show or hide the sidebar.
- **OPML**: import and export your feeds, folders included.
- **Settings**: a searchable settings window, or edit `settings.json` yourself.

## Use it with an AI assistant

Watchpost comes with `watchpost-mcp`, a small read-only [MCP](https://modelcontextprotocol.io) server. It lets any AI assistant that supports MCP search and read your articles, so you can ask things like "how many Android CVEs did my feeds mention this month?". It can't change anything. The articles it returns go to whichever assistant you connect, so a local model keeps them on your Mac.

It runs on your Mac as a local program, so it works with apps that can start one (desktop assistants, code editors, local-model apps). Assistants that only run in a web page can't use it.

Give your assistant this command:

```
/Applications/Watchpost.app/Contents/MacOS/watchpost-mcp
```

Most apps want it as a JSON entry in their MCP settings, which looks like this:

```
{"mcpServers": {"watchpost": {"command": "/Applications/Watchpost.app/Contents/MacOS/watchpost-mcp"}}}
```

Some have a command instead. For Claude Code that is `claude mcp add watchpost -- /Applications/Watchpost.app/Contents/MacOS/watchpost-mcp`. Where the settings live is different in every app, so check its MCP docs. I've only tried it with Claude Code. Other apps should work the same way but haven't been tested.

If you built the app yourself, use the path inside your own `Watchpost.app`. Set `WATCHPOST_DB` to point it at a different database.

It has three tools:

- `search`: uses the same search as the app. With no words it lists the newest articles. Results show an `in_title` flag, and the same story from several feeds appears once.
- `read`: the text of up to 10 articles by id, or just the parts around a pattern you give it.
- `count`: counts unique matches of a pattern across matching articles, such as CVE ids (`CVE-\d{4}-\d{4,}`).

## Build it

You need Xcode.

```
./build.sh
open Watchpost.app
```

The script signs with your Apple Development certificate if you have one, and otherwise ad-hoc. Run the tests with `swift test`. The tests in `Tests/WatchpostTests/Live` need network access or sample files, and only run when their environment variables are set. The variables are listed at the top of each file.

## Your data

Everything is in `~/Library/Application Support/Watchpost/watchpost.db`. If you used the old Go version, its database is copied over the first time you open Watchpost. A damaged database is set aside and a new one is started, and an upgrade makes a backup first.

## License

MIT, see [LICENSE](LICENSE).
