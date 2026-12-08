import SwiftUI

/// A link opened from a favorite or a pinned tab, in a card floating over the page (Arc's
/// Peek). As in Arc: the page it came from stays in view around it, dimmed; the card is the page
/// alone, nearly the window's height, with round buttons beside its top right corner to close
/// it, keep it as a tab, or put it in a split with the page under it. A click on the dimmed page
/// closes it too.
struct PeekCard: View {
    let tab: BrowserTab
    let profile: Profile
    /// False while the Chromium shell's Peek tab hasn't painted its first frame yet; covers the
    /// card with an opaque loading surface so the dimmed page behind never shows through the hole.
    var isPageReady: Bool = true
    @Environment(BrowserStore.self) private var store
    @Environment(PagePool.self) private var pool
    @Environment(\.colorScheme) private var colorScheme

    nonisolated static let cornerRadius: CGFloat = 12

    var body: some View {
        let _ = pool.indicator(for: tab.id).navigationRevision
        GeometryReader { geo in
            let card = Self.cardRect(in: geo.size)
            ZStack(alignment: .topLeading) {
                // Not over the card: in the Chromium shell its page is drawn under Kite's views.
                Color.black.opacity(colorScheme == .dark ? 0.5 : 0.32)
                    .clipShape(CardHole(card: card), style: FillStyle(eoFill: true))
                    .contentShape(.rect)
                    .onTapGesture(perform: close)
                PageHost(tab: tab, profile: profile)
                    .overlay {
                        if !isPageReady {
                            PeekLoadingPlaceholder(url: tab.url)
                                .transition(.asymmetric(
                                    insertion: .identity,
                                    removal: .opacity.animation(.easeOut(duration: 0.14))))
                        }
                    }
                    .overlay(alignment: .top) {
                        PageLoadingBar(tabID: tab.id)
                    }
                    .clipShape(.rect(cornerRadius: Self.cornerRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                            .strokeBorder(.primary.opacity(0.1), lineWidth: 0.5)
                    }
                    .cardShadow(cornerRadius: Self.cornerRadius, color: .black.opacity(0.3), radius: 28, y: 8)
                    .frame(width: card.width, height: card.height)
                    .offset(x: card.minX, y: card.minY)
                VStack(spacing: 10) {
                    PeekButton(symbol: "xmark", help: "Close (Esc)", action: close)
                    PeekButton(symbol: "arrow.up.left.and.arrow.down.right", help: "Open as Tab", action: openAsTab)
                    if let behind = splittablePageBehind {
                        PeekButton(symbol: "rectangle.split.2x1", help: "Open in Split View") { openInSplit(beside: behind) }
                    }
                }
                .offset(x: card.maxX + 18, y: card.minY + 4)
            }
        }
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.95)).combined(with: .offset(y: 20))
                .animation(.spring(response: 0.32, dampingFraction: 0.86)),
            removal: .opacity.animation(.easeOut(duration: 0.12))))
    }

    /// Most of the width, a little left of centre so the buttons fit beside it on the right, and
    /// nearly the whole height.
    static func cardRect(in size: CGSize) -> CGRect {
        let buttons: CGFloat = 70
        let side = max(24, size.width * 0.08)
        let width = max(240, size.width - 2 * side - buttons / 2)
        let x = max(0, (size.width - buttons - width) / 2)
        return CGRect(x: x, y: 8, width: width, height: max(200, size.height - 16))
    }

    /// The tab under the card, when it's one a split can be made with (a tab in the list, not a
    /// favorite's page).
    private var splittablePageBehind: BrowserTab.ID? {
        guard let id = store.selectedTab?.id, store.selectedSpace?.tabs.contains(where: { $0.id == id }) == true else { return nil }
        return id
    }

    private func openAsTab() {
        let live = pool.currentPage(of: tab.id)
        store.openPeekAsTab(title: live.title, url: live.url)
    }

    private func openInSplit(beside behind: BrowserTab.ID) {
        let id = tab.id
        openAsTab()
        // Once the card has gone: going, it takes its page out of wherever the page is shown,
        // which would leave the new pane empty.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { store.addToSplit(id, beside: behind) }
    }

    /// The card goes first and its page a moment later: closed with the card still there, the
    /// page's place showed dark for a frame before the page under it came back.
    private func close() {
        let id = tab.id
        store.peekTab = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { pool.close(id) }
    }
}

/// A white round button beside the Peek card, as Arc's.
private struct PeekButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.black.opacity(0.85))
                .frame(width: 36, height: 36)
                .background(Circle().fill(.white))
                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                .scaleEffect(hovering ? 1.08 : 1)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.snappy(duration: 0.15), value: hovering)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Opaque card surface shown inside Peek until Chromium paints the first frame of the new page,
/// preventing the background page underneath from bleeding through the transparent card hole.
private struct PeekLoadingPlaceholder: View {
    let url: URL

    var body: some View {
        ZStack {
            Color(nsColor: .textBackgroundColor)
            VStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                if let host = url.host(), !host.isEmpty {
                    Text(host)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Everything but the card.
private struct CardHole: Shape {
    let card: CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addRoundedRect(in: card, cornerSize: CGSize(width: PeekCard.cornerRadius, height: PeekCard.cornerRadius), style: .continuous)
        return path
    }
}
