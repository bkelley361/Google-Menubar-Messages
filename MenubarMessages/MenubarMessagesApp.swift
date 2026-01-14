import SwiftUI
import UserNotifications

@main
struct MenuBarMessagesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var popover = NSPopover()

    var lastUnreadCount: Int = 0
    var didInitialLoad = false

    func applicationDidFinishLaunching(_ notification: Notification) {

        // Ask for notification permission
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in }

        // Create popover
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 500, height: 700)

        // Menubar icon
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        updateIcon(unread: 0)

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
        }

        // Attach SwiftUI content
        popover.contentViewController = NSHostingController(
            rootView: MenuContent(onUnreadChange: { [weak self] unread in
                guard let self else { return }

                self.updateIcon(unread: unread)
                self.handleUnreadChange(unread)
            })
        )
    }

    // Handle popover open/close
    @objc func togglePopover(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(sender)
        } else if let button = statusItem.button {
            popover.show(
                relativeTo: button.bounds,
                of: button,
                preferredEdge: .minY
            )
        }
    }

    // Update badge based on unread count
    func handleUnreadChange(_ unread: Int) {

        if !didInitialLoad {
            didInitialLoad = true
            lastUnreadCount = unread
            return
        }

        // New messages arrived
        if unread > lastUnreadCount {
            let newMessages = unread - lastUnreadCount
            sendNotification(count: newMessages)
        }

        lastUnreadCount = unread
    }

    // macOS notification
    func sendNotification(count: Int) {
        let content = UNMutableNotificationContent()
        content.title = "New Message"
        content.body = count == 1
            ? "You have 1 new message."
            : "You have \(count) new messages."
        content.sound = UNNotificationSound.default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request)
    }

    // Draw the menubar icon with badge
    func updateIcon(unread: Int) {
        let icon = NSImage(size: NSSize(width: 18, height: 18))
        icon.lockFocus()

        // Draw a simple speech bubble as the base icon to avoid IconRendering/SF Symbols
        let bubbleRect = NSRect(x: 1.5, y: 3.0, width: 15.0, height: 12.0)
        let cornerRadius: CGFloat = 3.0
        let bubblePath = NSBezierPath(roundedRect: bubbleRect, xRadius: cornerRadius, yRadius: cornerRadius)
        NSColor.labelColor.setFill()
        bubblePath.fill()

        // Draw a small tail for the bubble
        let tailPath = NSBezierPath()
        tailPath.move(to: NSPoint(x: bubbleRect.minX + 4, y: bubbleRect.minY))
        tailPath.line(to: NSPoint(x: bubbleRect.minX + 7, y: bubbleRect.minY))
        tailPath.line(to: NSPoint(x: bubbleRect.minX + 5.5, y: bubbleRect.minY - 3))
        tailPath.close()
        NSColor.labelColor.setFill()
        tailPath.fill()

        if unread > 0 {
            let badgeSize: CGFloat = 7
            let badgeRect = NSRect(
                x: 11,
                y: 11,
                width: badgeSize,
                height: badgeSize
            )

            let cornerRadius: CGFloat = 2

            NSColor.systemRed.setFill()
            let badgePath = NSBezierPath(
                roundedRect: badgeRect,
                xRadius: cornerRadius,
                yRadius: cornerRadius
            )
            badgePath.fill()
        }

        icon.unlockFocus()
        statusItem.button?.image = icon
    }
}

