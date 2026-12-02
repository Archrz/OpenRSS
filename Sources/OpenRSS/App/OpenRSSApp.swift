import SwiftUI

@main
struct OpenRSSApp: App {
    @State private var library = Library()
    @AppStorage(Prefs.appearanceKey) private var appearance = Prefs.Default
        .appearance

    private var scheme: ColorScheme? {
        [ColorScheme?.none, .light, .dark][safe: appearance] ?? nil
    }

    init() {
        PageCleaner.prepare()
    }

    var body: some Scene {
        Window("OpenRSS", id: "main") {
            ContentView()
                .environment(library)
                .frame(minWidth: 960, minHeight: 560)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("Refresh All") { Task { await library.refreshAll() } }
                    .keyboardShortcut("r")
            }
        }

        Settings {
            SettingsView().environment(library)
        }
    }
}
