import SwiftUI

struct ContentView: View {
    @Environment(Library.self) private var library
    @AppStorage(Prefs.refreshMinutes) private var refreshMinutes = Prefs.Default
        .refreshMinutes
    @Environment(SettingsFile.self) private var settingsFile
    @State private var showSidebar = true
    @AppStorage("sidebarWidth") private var sidebarWidth = 180.0
    @AppStorage("listWidth") private var listWidth = 300.0

    private static let handle = 7.0
    private static let readerMin = 400.0

    private func widths(in total: Double) -> (sidebar: Double, list: Double) {
        let handles = (showSidebar ? 2 : 1) * Self.handle
        let sidebar =
            showSidebar
            ? min(sidebarWidth, max(150, total - 240 - Self.readerMin - handles))
            : 0
        let list = min(
            listWidth, max(240, total - sidebar - Self.readerMin - handles))
        return (sidebar, list)
    }

    var body: some View {
        @Bindable var library = library
        GeometryReader { geometry in
            let shown = widths(in: geometry.size.width)
            HStack(spacing: 0) {
                if showSidebar {
                    SidebarView()
                        .frame(width: shown.sidebar)
                        .frame(maxHeight: .infinity)
                    ResizeHandle(width: $sidebarWidth, range: 150...300)
                }
                ArticleListView(leadingInset: showSidebar ? 0 : 72)
                    .frame(width: shown.list)
                    .frame(maxHeight: .infinity)
                ResizeHandle(width: $listWidth, range: 240...520)
                ReaderView()
                    .frame(minWidth: Self.readerMin, maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.container, edges: .top)
        .background(Style.surface)
        .background(WindowConfigurator())
        .onAppear {
            settingsFile.savedSearches = (
                get: { library.savedSearches },
                set: { library.savedSearches = $0 }
            )
            settingsFile.start(
                keepPerFeed: (
                    get: { library.articleCap },
                    set: { library.articleCap = $0 }
                ))
        }
        .font(.ui())
        .sheet(isPresented: $library.showingReadURL) { ReadURLSheet() }
        .background {
            Button("Toggle Sidebar") { showSidebar.toggle() }
                .keyboardShortcut("\\", modifiers: .command)
                .frame(width: 0, height: 0)
                .opacity(0)
        }
        .task(id: refreshMinutes) {
            await library.refreshAll()
            guard refreshMinutes > 0 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(refreshMinutes * 60))
                await library.refreshAll()
            }
        }
        .task(id: "\(library.query)|\(library.selectedFeed)") {
            do { try await Task.sleep(for: .milliseconds(150)) } catch {
                return
            }
            await library.search()
        }
    }
}
