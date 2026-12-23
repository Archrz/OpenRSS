import SwiftUI

extension SidebarView {
    @ViewBuilder
    var smartRows: some View {
        smartRow("All Articles", "tray.full", 0)
        smartRow(
            "Alerts", "bell", Library.alertsID, count: library.alertCount)
        smartRow("Today", "sun.max", Library.todayID)
        smartRow(
            "Unread", "circle.dotted", Library.unreadID,
            count: library.totalUnread)
        smartRow("Digest", "text.justify.left", Library.digestID)
        smartRow("Starred", "star", Library.starredID)
        if let saved = library.savedFeed {
            smartRow(
                "Saved Pages", "bookmark", saved.id,
                count: library.unread[saved.id] ?? 0
            )
            .contextMenu {
                Button("Remove Saved Pages…", role: .destructive) {
                    feedToRemove = saved
                }
            }
        }
    }

    @ViewBuilder
    var savedSearchRows: some View {
        if !library.savedSearches.isEmpty {
            Text("Saved searches")
                .font(.ui(11, .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Style.space8)
                .frame(height: Style.rowHeight)
                .padding(.top, Style.space16)
            ForEach(library.savedSearches, id: \.self) { savedSearchRow($0) }
        }
    }

    func iconRow(
        _ title: String, _ icon: String, selected: Bool,
        action: @escaping () -> Void, count: Int? = nil
    ) -> some View {
        SidebarRow(selected: selected, action: action) {
            HStack(spacing: Style.space8) {
                Image(systemName: icon).font(.ui(11))
                    .foregroundStyle(.secondary).frame(width: Style.space16)
                Text(title).font(.ui(12)).lineLimit(1)
                Spacer(minLength: Style.space8)
                if let count { CountText(count: count) }
            }
        }
    }

    func smartRow(
        _ title: String, _ icon: String, _ id: Int64, count: Int = 0
    ) -> some View {
        iconRow(
            title, icon, selected: library.selectedFeed == id,
            action: { library.selectedFeed = id }, count: count)
    }

    func savedSearchRow(_ text: String) -> some View {
        iconRow(
            text, "magnifyingglass", selected: library.query == text,
            action: { library.query = text }
        )
        .contextMenu {
            Button("Remove Saved Search", role: .destructive) {
                library.removeSavedSearch(text)
            }
        }
    }

    var navigationOrder: [Int64] {
        [
            0, Library.alertsID, Library.todayID, Library.unreadID,
            Library.digestID, Library.starredID,
        ]
            + (library.savedFeed.map { [$0.id] } ?? [])
            + sections.flatMap { section -> [Int64] in
                let header =
                    library.folders.firstIndex(of: section.folder).map {
                        [Library.folderID($0)]
                    } ?? []
                return header
                    + (collapsed.contains(section.name)
                        ? [] : section.feeds.map(\.id))
            }
    }

    func step(_ direction: Int) -> KeyPress.Result {
        let order = navigationOrder
        guard let index = order.firstIndex(of: library.selectedFeed) else {
            return .ignored
        }
        library.selectedFeed =
            order[max(0, min(order.count - 1, index + direction))]
        return .handled
    }
}
