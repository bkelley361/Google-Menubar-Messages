import SwiftUI
import WebKit
import AppKit
import Combine

public struct WebView: NSViewRepresentable {
    private final class DraggableHostingView: NSView {
        weak var forwardedView: NSView?
        private var initialLocation: NSPoint = .zero

        override var acceptsFirstResponder: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? {
            // Let subviews (the WKWebView) get events normally
            return super.hitTest(point)
        }

        override func mouseDown(with event: NSEvent) {
            guard let window = self.window else { return }
            initialLocation = window.convertPoint(toScreen: event.locationInWindow)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let window = self.window else { return }
            let currentLocation = window.convertPoint(toScreen: event.locationInWindow)
            let dx = currentLocation.x - initialLocation.x
            let dy = currentLocation.y - initialLocation.y
            var frame = window.frame
            frame.origin.x += dx
            frame.origin.y += dy
            window.setFrame(frame, display: true)
            initialLocation = currentLocation
        }
    }

    public final class BadgeView: NSView {
        private let backgroundView = NSView()
        private let label = NSTextField(labelWithString: "0")
        var count: Int = 0 { didSet { updateAppearance() } }

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            translatesAutoresizingMaskIntoConstraints = false

            backgroundView.wantsLayer = true
            backgroundView.translatesAutoresizingMaskIntoConstraints = false
            backgroundView.layer?.backgroundColor = NSColor.systemRed.cgColor
            backgroundView.layer?.cornerRadius = 11

            label.font = NSFont.boldSystemFont(ofSize: 12)
            label.textColor = .white
            label.alignment = .center
            label.translatesAutoresizingMaskIntoConstraints = false
            label.setContentCompressionResistancePriority(.required, for: .horizontal)

            addSubview(backgroundView)
            addSubview(label)

            NSLayoutConstraint.activate([
                backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
                backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),
                backgroundView.topAnchor.constraint(equalTo: topAnchor),
                backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor),

                label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
                label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
                label.topAnchor.constraint(equalTo: topAnchor, constant: 2),
                label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2)
            ])

            isHidden = true
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        private func updateAppearance() {
            isHidden = (count <= 0)
            needsLayout = true
        }
    }

    public let url: URL
    public let onUnreadChange: (Int) -> Void
    public var showsOverlayBadge: Bool = true

    public init(url: URL, showsOverlayBadge: Bool = true, onUnreadChange: @escaping (Int) -> Void) {
        self.url = url
        self.showsOverlayBadge = showsOverlayBadge
        self.onUnreadChange = onUnreadChange
    }

    public func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let userContentController = WKUserContentController()
        configuration.userContentController = userContentController
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        userContentController.add(context.coordinator, name: "badgeUpdate")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        // Make background transparent/non-opaque to avoid compositing glitches
        webView.setValue(false, forKey: "drawsBackground")
        webView.layer?.backgroundColor = NSColor.clear.cgColor
        // Set a Safari-like user agent for compatibility
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        context.coordinator.webView = webView
        context.coordinator.lastLoadedURL = url

        // Add a native overlay badge so it won't get clipped by page content
        if context.coordinator.badgeView == nil {
            let badge = BadgeView()
            context.coordinator.badgeView = badge
            webView.addSubview(badge)
            // Position in the top-right with safe insets
            NSLayoutConstraint.activate([
                badge.topAnchor.constraint(equalTo: webView.topAnchor, constant: 10),
                badge.trailingAnchor.constraint(equalTo: webView.trailingAnchor, constant: -10)
            ])
        }

        // Inject CSS to support window dragging across the whole page, while excluding interactive controls.
        let dragCSS = """
        const style = document.createElement('style');
        style.innerHTML = `
          html, body { -webkit-app-region: drag; }
          input, textarea, button, select, a, [role="button"], [contenteditable], iframe { -webkit-app-region: no-drag !important; }
        `;
        document.documentElement.appendChild(style);
        """
        let dragCSSScript = WKUserScript(source: dragCSS, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        configuration.userContentController.addUserScript(dragCSSScript)

        // Inject JS to detect unread badges and notify native side continuously.
        let badgeJS = """
        (function() {
          function parseCountFromText(text) {
            if (!text) return 0;
            const m = String(text).match(/\\d+/);
            if (!m) return 0;
            return parseInt(m[0], 10) || 0;
          }

          function findCount() {
            // Try common selectors
            const selectors = [
              '.unread-count', '.badge.unread', '#unreadCount', '.notification-count', '.badge-count',
              '[data-unread-count]', '[aria-label*="unread"]', '[aria-label*="Unread"]'
            ];
            for (const sel of selectors) {
              const el = document.querySelector(sel);
              if (el) {
                const txt = (el.getAttribute('data-unread-count') || el.textContent || '').trim();
                const n = parseCountFromText(txt);
                if (n > 0) return n;
              }
            }
            // Fallback: look in the document title like "Inbox (3)"
            const title = document.title || '';
            const n = parseCountFromText(title);
            return n;
          }

          let last = -1;
          function reportIfChanged() {
            const n = findCount();
            if (n !== last) {
              last = n;
              try { window.webkit.messageHandlers.badgeUpdate.postMessage(n); } catch (e) {}
            }
          }

          // Initial report
          reportIfChanged();

          // Observe DOM mutations for changes that might affect badges
          const observer = new MutationObserver(() => {
            reportIfChanged();
          });
          observer.observe(document.documentElement, { childList: true, subtree: true, attributes: true, characterData: true });

          // Periodic safety poll for SPAs or title-only updates
          setInterval(reportIfChanged, 3000);
        })();
        """
        let badgeScript = WKUserScript(source: badgeJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        configuration.userContentController.addUserScript(badgeScript)

        webView.load(URLRequest(url: url))

        return webView
    }

    public func updateNSView(_ nsView: WKWebView, context: Context) {
        if context.coordinator.lastLoadedURL != url {
            nsView.load(URLRequest(url: url))
            context.coordinator.lastLoadedURL = url
        }
        // Keep the overlay badge visible and positioned
        if let badge = context.coordinator.badgeView {
            nsView.addSubview(badge, positioned: .above, relativeTo: nil)
        }
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        weak var webView: WKWebView?
        var lastLoadedURL: URL?
        var badgeView: BadgeView?
        let parent: WebView

        init(parent: WebView) {
            self.parent = parent
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Ensure badge stays above web content layers
            if let badge = badgeView {
                webView.addSubview(badge, positioned: .above, relativeTo: nil)
            }
        }

        public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "badgeUpdate" else { return }
            func handle(_ n: Int) {
                DispatchQueue.main.async {
                    self.parent.onUnreadChange(n)
                    if self.parent.showsOverlayBadge {
                        self.badgeView?.count = n
                    }
                }
            }
            if let n = message.body as? Int {
                handle(n)
            } else if let s = message.body as? String, let n = Int(s) {
                handle(n)
            }
        }

        public func webView(_ webView: WKWebView,
                            createWebViewWith configuration: WKWebViewConfiguration,
                            for navigationAction: WKNavigationAction,
                            windowFeatures: WKWindowFeatures) -> WKWebView? {
            // Handle target=_blank by opening in the same webview
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }

        deinit {
            webView?.configuration.userContentController.removeScriptMessageHandler(forName: "badgeUpdate")
        }
    }
}
