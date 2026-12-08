import SwiftUI

struct ContentView: View {
    @Environment(Library.self) private var library
    @AppStorage(Prefs.refreshMinutes) private var refreshMinutes = Prefs.Default
        .refreshMinutes
    @Environment(SettingsFile.self) private var settingsFile
    @State private var showSidebar = true

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 320)
        } content: {
            ArticleListView()
                .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 560)
        } detail: {
            ReaderView()
        }
        .task {
            while !Task.isCancelled {
                await library.refreshAll()
                try? await Task.sleep(for: .seconds(1800))
            }
        }
        .task(id: library.query) {
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            library.search()
        }
    }
}
