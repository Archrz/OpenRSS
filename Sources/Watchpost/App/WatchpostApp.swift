import SwiftUI

@main
struct WatchpostApp: App {
    @State private var library = Library()
    @State private var settingsFile = SettingsFile()
    @AppStorage(Prefs.appearanceKey) private var appearance = Prefs.Default
        .appearance

    private var scheme: ColorScheme? {
        [ColorScheme?.none, .light, .dark][safe: appearance] ?? nil
    }

    init() {
        Prefs.registerDefaults()
        PageCleaner.prepare()
    }

    var body: some Scene {
        Window("Watchpost", id: "main") {
            ContentView()
                .environment(library)
                .environment(settingsFile)
                .frame(minWidth: 960, minHeight: 560)
                .preferredColorScheme(scheme)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("Refresh All") { Task { await library.refreshAll() } }
                    .keyboardShortcut("r")
                Button("Read Article from URL…") { library.showingReadURL = true }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView().environment(library).environment(settingsFile)
                .preferredColorScheme(scheme)
        }
    }
}
