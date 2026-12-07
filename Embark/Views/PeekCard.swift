import SwiftUI

/// A link opened from a favorite, in a card floating over the page (Arc's Peek). Close it to
/// go back to the favorite, or open it as a tab to keep it.
struct PeekCard: View {
    let tab: BrowserTab
    let profile: Profile
    @Environment(BrowserStore.self) private var store
    @Environment(PagePool.self) private var pool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let _ = pool.indicator(for: tab.id).navigationRevision
        let live = pool.currentPage(of: tab.id)
        GeometryReader { geo in
        // As Arc's: the page it came from stays in view around it, dimmed, and a click there
        // closes it; the card sits in the middle with room on every side.
        let width = max(200, min(geo.size.width - 2 * max(40, geo.size.width * 0.07), 1240))
        let top = max(28, geo.size.height * 0.045), bottom = max(24, geo.size.height * 0.04)
        let height = max(200, geo.size.height - top - bottom)
        let card = CGRect(x: (geo.size.width - width) / 2, y: top, width: width, height: height)
        ZStack {
            // Not over the card: in the Chromium shell its page is drawn under Kite's views.
            Color.black.opacity(colorScheme == .dark ? 0.55 : 0.4)
                .clipShape(CardHole(card: card), style: FillStyle(eoFill: true))
                .contentShape(.rect)
                .onTapGesture(perform: close)
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button(action: close) { Image(systemName: "xmark") }
                        .help("Close (Esc)")
                    FaviconView(url: live.url ?? tab.url, size: 14)
                    Text((live.url ?? tab.url).host() ?? live.title ?? tab.title)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        store.openPeekAsTab(title: live.title, url: live.url)
                    } label: {
                        Label("Open as Tab", systemImage: "arrow.up.left.and.arrow.down.right")
                            .labelStyle(.titleAndIcon)
                    }
                    .help("Keep it as a tab")
                }
                .buttonStyle(.borderless)
                .font(.system(size: 12))
                .padding(.horizontal, 12)
                .frame(height: 34)
                PageHost(tab: tab, profile: profile)
            }
            // The header's background inside the clip, so no light hairline shows past its edge.
            // Only the header's: the page paints its own, and in the Chromium shell Chrome's
            // page shows through from under the card.
            .background(alignment: .top) { Rectangle().fill(.background).frame(height: 34) }
            .clipShape(.rect(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.primary.opacity(0.12), lineWidth: 0.5)
            }
            .cardShadow(cornerRadius: 12, color: .black.opacity(0.35), radius: 30, y: 10)
            .frame(width: card.width, height: card.height)
            .position(x: card.midX, y: card.midY)
        }
        }
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.94)).combined(with: .offset(y: 24))
                .animation(.spring(response: 0.32, dampingFraction: 0.86)),
            removal: .opacity.animation(.easeOut(duration: 0.12))))
    }

    /// The card goes first and its page a moment later: closed with the card still there, the
    /// page's place showed dark for a frame before the page under it came back.
    private func close() {
        let id = tab.id
        store.peekTab = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { pool.close(id) }
    }
}

/// Everything but the card.
private struct CardHole: Shape {
    let card: CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addRoundedRect(in: card, cornerSize: CGSize(width: 12, height: 12), style: .continuous)
        return path
    }
}
