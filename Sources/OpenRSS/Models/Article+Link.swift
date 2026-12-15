import AppKit

extension Article {
    func openInBrowser() {
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }

    var cleanLink: String {
        guard var parts = URLComponents(string: link) else { return link }
        parts.fragment = nil
        parts.queryItems = parts.queryItems?.filter {
            let name = $0.name.lowercased()
            return
                !(name.hasPrefix("utm_")
                || ["fbclid", "gclid", "mc_cid", "mc_eid", "ref", "ocid"]
                    .contains(name))
        }
        if parts.queryItems?.isEmpty == true { parts.queryItems = nil }
        return parts.string ?? link
    }

    func copyLink() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cleanLink, forType: .string)
    }
}
