import SwiftUI

struct ContentView: View {
    @Environment(Library.self) private var library
    @AppStorage(Prefs.refreshMinutes) private var refreshMinutes = Prefs.Default
        .refreshMinutes
    @Environment(SettingsFile.self) private var settingsFile
    @State private var showSidebar = true
    @AppStorage("sidebarWidth") private var sidebarWidth = 180.0
    @AppStorage("listWidth") private var listWidth = 300.0
    @State private var available = 10_000.0

    private var shownListWidth: Double {
        min(listWidth, max(240, available - (showSidebar ? sidebarWidth + 1 : 0) - 401))
    }

    var body: some View {
        @Bindable var library = library
        HStack(spacing: 0) {
            if showSidebar {
                SidebarView()
                    .frame(width: sidebarWidth)
                    .frame(maxHeight: .infinity)
                ResizeHandle(width: $sidebarWidth, range: 150...300)
            }
            ArticleListView(leadingInset: showSidebar ? 0 : 72)
                .frame(width: shownListWidth)
                .frame(maxHeight: .infinity)
            ResizeHandle(width: $listWidth, range: 240...520)
            ReaderView()
                .frame(minWidth: 400, maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: Double.self) { $0.size.width } action: {
            available = $0
        }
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
