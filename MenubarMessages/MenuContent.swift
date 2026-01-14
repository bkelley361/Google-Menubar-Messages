import SwiftUI

struct MenuContent: View {
    var onUnreadChange: (Int) -> Void
    var body: some View {
        WebView(
            url: URL(string: "https://messages.google.com/web")!,
            onUnreadChange: onUnreadChange
        )
        .frame(width: 500, height: 700)
    }
}
