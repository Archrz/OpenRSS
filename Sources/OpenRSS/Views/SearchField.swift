import SwiftUI

struct SearchField: View {
    @Environment(Library.self) private var library
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var library = library

        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search all articles", text: $library.query)
                .textFieldStyle(.plain)
                .focused($focused)
            if !library.query.isEmpty {
                Button(
                    "Save Search",
                    systemImage: library.savedSearches.contains(library.query)
                        ? "bookmark.fill" : "bookmark"
                ) {
                    library.saveCurrentSearch()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                Button("Clear", systemImage: "xmark.circle.fill") {
                    library.query = ""
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .focusSearch)) {
            _ in focused = true
        }
        .padding(8)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background {
            Button("Find") { focused = true }
                .keyboardShortcut("f")
                .frame(width: 0, height: 0)
                .opacity(0)
        }
    }
}
