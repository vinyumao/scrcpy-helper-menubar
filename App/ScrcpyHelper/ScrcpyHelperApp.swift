import AppKit
import ScrcpyHelperCore
import SwiftUI

@main
struct ScrcpyHelperApp: App {
    @StateObject private var appModel = AppModel()
    @State private var deviceClicks = DeviceMenuDoubleClick()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appModel)
        } label: {
            MenuBarLabel(ready: appModel.toolStatus.allReady, deviceCount: appModel.devices.count)
                .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { note in
                    guard let menu = note.object as? NSMenu else { return }
                    deviceClicks.start(menu: menu, model: appModel)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { note in
                    if let menu = note.object as? NSMenu { deviceClicks.stop(menu: menu) }
                }
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .environmentObject(appModel)
                .raiseWindowOnAppear()
        }
    }
}

@MainActor
private final class DeviceMenuDoubleClick {
    private weak var trackedMenu: NSMenu?
    private var observer: CFRunLoopObserver?

    func start(menu: NSMenu, model: AppModel) {
        guard menu.supermenu == nil else { return }
        if let observer { CFRunLoopObserverInvalidate(observer) }
        trackedMenu = menu
        // Native menus consume clicks in their own tracking loop, before local event monitors.
        let observer = CFRunLoopObserverCreateWithHandler(
            nil, CFRunLoopActivity.beforeSources.rawValue, true, 0
        ) { [weak menu, weak model] observer, _ in
            // AppKit may process both edges before the next pass through the run loop.
            guard let event = NSApp.currentEvent,
                  event.type == .leftMouseDown || event.type == .leftMouseUp,
                  event.clickCount == 2, let menu, let model,
                  let window = event.window, let item = menu.highlightedItem, item.hasSubmenu,
                  // The parent stays highlighted while the pointer is inside its submenu.
                  item.accessibilityFrame().contains(window.convertPoint(toScreen: event.locationInWindow)),
                  let device = model.devices.first(where: { model.deviceTitle($0) == item.title }),
                  model.canLaunch(device) else { return }

            // Stop before dismissing the menu so a double-click can only launch once.
            CFRunLoopObserverInvalidate(observer)
            menu.cancelTracking()
            model.launchDefaultDisplay(for: device)
        }
        self.observer = observer
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, CFRunLoopMode(RunLoop.Mode.eventTracking.rawValue as CFString))
    }

    func stop(menu: NSMenu) {
        guard trackedMenu === menu else { return }
        if let observer { CFRunLoopObserverInvalidate(observer) }
        observer = nil
        trackedMenu = nil
    }
}

struct MenuBarLabel: View {
    let ready: Bool
    let deviceCount: Int

    var body: some View {
        HStack(spacing: 2) {
            Image("MenuBarIcon")
                .renderingMode(.template)
            if !ready {
                Text("!")
                    .font(.caption2.bold())
            } else if deviceCount > 0 {
                Text("\(min(deviceCount, 99))")
                    .font(.caption2.monospacedDigit())
            }
        }
    }
}
