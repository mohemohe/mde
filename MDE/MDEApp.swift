import SwiftUI

@main
struct MDEApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: MarkdownDocument()) { file in
            ContentView(document: file.$document)
                .frame(minWidth: 480, minHeight: 360)
                .background(WindowSizeRecorder())
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact)
        .defaultWindowPlacement { _, _ in
            // Position stays with the system; only the size follows the last window.
            guard let size = WindowSizeStore.lastSize else {
                return WindowPlacement()
            }
            return WindowPlacement(x: nil, y: nil, width: size.width, height: size.height)
        }

        Settings {
            SettingsView()
        }
    }
}

/// Size of the most recently resized or closed document window. Last write wins
/// across windows.
enum WindowSizeStore {
    private static let key = "lastDocumentWindowSize"

    static var lastSize: CGSize? {
        guard let string = UserDefaults.standard.string(forKey: key) else { return nil }
        let size = NSSizeFromString(string)
        return size.width > 0 && size.height > 0 ? size : nil
    }

    static func record(_ window: NSWindow) {
        // A full-screen frame is the screen, not a size the user picked.
        guard !window.styleMask.contains(.fullScreen),
              let size = window.contentView?.frame.size else { return }
        UserDefaults.standard.set(NSStringFromSize(size), forKey: key)
    }
}

/// Records the hosting window's size when the user finishes resizing it or closes it.
private struct WindowSizeRecorder: NSViewRepresentable {
    func makeNSView(context: Context) -> RecorderView {
        RecorderView()
    }

    func updateNSView(_ nsView: RecorderView, context: Context) {}

    final class RecorderView: NSView {
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            let names: [Notification.Name] = [NSWindow.didEndLiveResizeNotification, NSWindow.willCloseNotification]
            observers = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { notification in
                    guard let window = notification.object as? NSWindow else { return }
                    MainActor.assumeIsolated {
                        WindowSizeStore.record(window)
                    }
                }
            }
        }

        deinit {
            observers.forEach(NotificationCenter.default.removeObserver)
        }
    }
}
