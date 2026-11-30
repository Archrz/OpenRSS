# OpenRSS

> [!Warning]
> OpenRSS is a beta software that is actively being developed, USE AT YOUR OWN RISK.

This is a project that is built to read through multiple articales and search across all of them, completely locally.

OpenRSS is built to run on macOS and will be for some time going forward.

## features

Search: Allows search across all cached articales downloaded, by using either keywords like this: security, android, iphone or exact wording like: "zero day", "github has issues"

Sidebar: The sidebar has all the sites on the left and can refresh individually or all at once using the refresh all at the top.

Settings menu: with a settings menu you can clear cached articales or import a opml file or export current.

Reading: In the main window, your articles with fill up the screen. By clicking on OpenRSS will go to the site and parse it into the app itself so you can read it inside OpenRSS without having to do anything else.

## build

OpenRSS is a native SwiftUI app. You need Xcode installed.

```
./build.sh
open OpenRSS.app
```

`build.sh` signs the app with your Apple Development certificate if one is in your keychain, otherwise ad-hoc. Run the tests with `swift test`.

Your data lives in `~/Library/Application Support/OpenRSS/openrss.db`. On first launch an existing database from the Go version (`~/.local/share/openrss/openrss.db`) is copied there.
