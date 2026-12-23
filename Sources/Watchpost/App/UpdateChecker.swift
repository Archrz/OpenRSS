import AppKit

@MainActor
enum UpdateChecker {
    private struct Release: Decodable {
        let tagName: String
        let htmlUrl: URL
    }

    static func isNewer(_ tag: String, than current: String) -> Bool {
        let latest = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return latest.compare(current, options: .numeric) == .orderedDescending
    }

    static func check(manual: Bool) async {
        let current =
            Bundle.main.infoDictionary?["CFBundleShortVersionString"]
            as? String ?? "0"
        guard
            let url = URL(
                string:
                    "https://api.github.com/repos/Archrz/Watchpost/releases/latest"
            ),
            let (data, _) = try? await URLSession.shared.data(from: url),
            let release = try? {
                let decoder = JSONDecoder()
                decoder.keyDecodingStrategy = .convertFromSnakeCase
                return try decoder.decode(Release.self, from: data)
            }()
        else {
            if manual {
                show("Couldn't check for updates", "Try again in a moment.")
            }
            return
        }
        guard isNewer(release.tagName, than: current) else {
            if manual {
                show("Watchpost is up to date", "You have version \(current).")
            }
            return
        }
        let alert = NSAlert()
        alert.messageText = "Watchpost \(release.tagName) is available"
        alert.informativeText = "You have version \(current)."
        alert.addButton(withTitle: "Open Release Page")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(release.htmlUrl)
        }
    }

    private static func show(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }
}
