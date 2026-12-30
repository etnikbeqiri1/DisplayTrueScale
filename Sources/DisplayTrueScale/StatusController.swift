import AppKit
import SwiftUI

final class StatusController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private let store: DisplayStore

    init(store: DisplayStore) {
        self.store = store
        super.init()
        let host = NSHostingController(rootView: PanelView(store: store))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        statusItem.button?.image = Icon.statusImage()
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)
        store.onNeedsAttention = { [weak self] in self?.show() }
    }

    @objc private func toggle() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            show()
        }
    }

    private func show() {
        guard let button = statusItem.button, !popover.isShown else { return }
        store.refresh()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }
}
