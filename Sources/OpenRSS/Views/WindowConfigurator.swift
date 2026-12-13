import AppKit
import SwiftUI

struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> ConfiguratorView {
        ConfiguratorView(resizable: resizable)
    }

    func updateNSView(_ view: ConfiguratorView, context: Context) {
        view.resizable = resizable
        view.apply()
    }
}

final class ConfiguratorView: NSView {
    required init?(coder: NSCoder) { nil }

    func apply() {
        guard let window else { return }
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = Style.surfaceColor
        window.styleMask.insert(.fullSizeContentView)
        if window.toolbar == nil {
            window.toolbar = NSToolbar(identifier: "OpenRSS.titlebar")
        }
        window.toolbarStyle = .unified
        raiseTitlebar(of: window)
        if resizable {
            window.styleMask.formUnion([.miniaturizable, .resizable])
            window.standardWindowButton(.zoomButton)?.isEnabled = true
            window.standardWindowButton(.miniaturizeButton)?.isEnabled = true
        }
    }

}
