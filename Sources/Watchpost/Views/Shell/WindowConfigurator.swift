import AppKit
import SwiftUI

struct WindowConfigurator: NSViewRepresentable {
    var resizable = false

    func makeNSView(context: Context) -> ConfiguratorView {
        ConfiguratorView(resizable: resizable)
    }

    func updateNSView(_ view: ConfiguratorView, context: Context) {
        view.resizable = resizable
        view.apply()
    }
}

final class ConfiguratorView: NSView {
    var resizable: Bool
    private var observers: [NSObjectProtocol] = []

    init(resizable: Bool) {
        self.resizable = resizable
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let window else { return }
        apply()
        observers = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didEnterFullScreenNotification,
            NSWindow.didExitFullScreenNotification,
        ].map { name in
            NotificationCenter.default.addObserver(
                forName: name, object: window, queue: .main
            ) { [weak self] _ in self?.apply() }
        }
        DispatchQueue.main.async { [weak self] in self?.apply() }
    }

    func apply() {
        guard let window else { return }
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = Style.surfaceColor
        if !window.styleMask.contains(.fullSizeContentView) {
            window.styleMask.insert(.fullSizeContentView)
        }
        if window.toolbar == nil {
            window.toolbar = NSToolbar(identifier: "Watchpost.titlebar")
        }
        window.toolbarStyle = .unified
        raiseTitlebar(of: window)
        if resizable {
            window.styleMask.formUnion([.miniaturizable, .resizable])
            window.standardWindowButton(.zoomButton)?.isEnabled = true
            window.standardWindowButton(.miniaturizeButton)?.isEnabled = true
        }
    }

    private func raiseTitlebar(of window: NSWindow) {
        guard let frame = window.contentView?.superview,
            let bar = frame.subviews.first(where: {
                String(describing: type(of: $0)) == "NSTitlebarContainerView"
            }),
            frame.subviews.last !== bar
        else { return }
        frame.addSubview(bar, positioned: .above, relativeTo: nil)
    }
}
