import SwiftUI

extension SidebarView {
    var sections: [(name: String, folder: String, feeds: [Feed])] {
        let listed = library.feeds.filter { $0.url != Library.savedURL }
        let loose = listed.filter { $0.folder.isEmpty }
        let folders = library.folders.map { name in
            (
                name: name, folder: name,
                feeds: listed.filter { $0.folder == name }
            )
        }
        let head = library.folders.isEmpty ? "Feeds" : "Other"
        return (loose.isEmpty ? [] : [(head, "", loose)]) + folders
    }

    func draggedFeeds(_ items: [String]) -> [Feed] {
        items.compactMap { item in
            guard item.hasPrefix(FeedDrag.prefix),
                let id = Int64(item.dropFirst(FeedDrag.prefix.count))
            else { return nil }
            return library.feeds.first { $0.id == id }
        }
    }

    func moveFeeds(_ items: [String], to folder: String) -> Bool {
        let moving = draggedFeeds(items).filter { $0.folder != folder }
        moving.forEach { library.setFolder(folder, for: $0) }
        return !moving.isEmpty
    }

    func targeting(_ key: String) -> (Bool) -> Void {
        { targeted in
            if targeted {
                dropTarget = key
            } else if dropTarget == key {
                dropTarget = nil
            }
        }
    }

    var newFolderDropZone: some View {
        HStack(spacing: Style.space8) {
            Image(systemName: "folder.badge.plus").font(.ui(11))
                .frame(width: Style.space16)
            Text("Drop for new folder").font(.ui(11)).lineLimit(1)
            Spacer()
        }
        .foregroundStyle(.tertiary)
        .padding(.horizontal, Style.space8)
        .frame(height: Style.rowHeight)
        .contentShape(Rectangle())
        .background(
            dropTarget == "new"
                ? Color.accentColor.opacity(Style.washStrong) : .clear,
            in: RoundedRectangle(cornerRadius: Style.radius)
        )
        .dropDestination(for: String.self) { items, _ in
            guard let feed = draggedFeeds(items).first else { return false }
            promptNewFolder(for: feed)
            return true
        } isTargeted: {
            targeting("new")($0)
        }
    }

    func sectionHeader(_ name: String, folder: String) -> some View {
        let open = !collapsed.contains(name)
        let id = library.folders.firstIndex(of: folder).map(Library.folderID)
        let selected = id != nil && library.selectedFeed == id
        func toggle() {
            if open { collapsed.insert(name) } else { collapsed.remove(name) }
        }
        return HStack(spacing: Style.space4) {
            Button(action: toggle) {
                Image(systemName: "chevron.right")
                    .font(.ui(9, .semibold))
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .frame(width: Style.space16, height: Style.rowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                if let id { library.selectedFeed = id } else { toggle() }
            } label: {
                HStack {
                    Text(name).font(.ui(11, .medium))
                    Spacer()
                }
                .frame(height: Style.rowHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(selected ? .primary : .secondary)
        .padding(.horizontal, Style.space8)
        .background(
            dropTarget == name
                ? Color.accentColor.opacity(Style.washStrong)
                : (selected
                    ? Color.accentColor.opacity(Style.washSoft) : .clear),
            in: RoundedRectangle(cornerRadius: Style.radius)
        )
        .dropDestination(for: String.self) { items, _ in
            moveFeeds(items, to: folder)
        } isTargeted: {
            targeting(name)($0)
        }
    }
}
