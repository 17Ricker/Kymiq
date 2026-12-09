import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = AppController()
    var openMainWindow: (() -> Void)?

    func activateAndOpenMainWindow() {
        NSApp.setActivationPolicy(.regular)
        openMainWindow?()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        activateAndOpenMainWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }
}

@main
struct KymiqApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Kymiq", id: "advanced-eq") {
            AdvancedEQWindowView(controller: appDelegate.controller)
                .onAppear {
                    appDelegate.openMainWindow = { openWindow(id: "advanced-eq") }
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                }
                .onDisappear {
                    NSApp.setActivationPolicy(.accessory)
                }
        }
        .defaultSize(width: 1080, height: 700)

        MenuBarExtra {
            MenuBarPopoverView(controller: appDelegate.controller)
                .onAppear {
                    appDelegate.openMainWindow = { openWindow(id: "advanced-eq") }
                }
        } label: {
            Image(nsImage: MenuBarIcon.statusBarImage(isEnabled: appDelegate.controller.isEQEnabled))
                .onAppear {
                    appDelegate.openMainWindow = { openWindow(id: "advanced-eq") }
                }
        }
        .menuBarExtraStyle(.window)
    }
}
