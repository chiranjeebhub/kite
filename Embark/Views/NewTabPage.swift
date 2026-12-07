import SwiftUI

/// What a space shows when nothing is open in it: the time, a search field that opens the
/// command bar, the space's favorites (or most visited sites), pages to jump back into and a
/// few actions, down the left of the space's sky, where a kite flies (see KiteSky). Typing
/// anywhere starts a search.
struct NewTabPage: View {
    @Environment(BrowserStore.self) private var store
    @Environment(PagePool.self) private var pool
    @Environment(\.openWindow) private var openWindow
    @FocusState private var focused: Bool
    @State private var appeared = false
    /// Worked out when the space or its history changes, not on every redraw: most visited
    /// goes through up to 20,000 pages.
    @State private var recent: [HistoryEntry] = []
    @State private var topSites: [HistoryEntry] = []

    var body: some View {
        let space = store.selectedSpace
        let theme = store.draftTheme ?? space?.resolvedTheme ?? SpaceTheme(tint: .graphite)
        let wallpaper = space?.resolvedWallpaper ?? .default
        GeometryReader { geo in
            // A column down the left; the sky to its right is the kite's.
            let leading = min(max(54, geo.size.width * 0.07), 110)
            let column = min(452, max(240, geo.size.width - leading * 2))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Group {
                        header(space: space)
                            .reveal(appeared, delay: 0)
                        searchField
                            .padding(.top, 24)
                            .reveal(appeared, delay: 0.015)
                        if let space, !space.favorites.isEmpty {
                            TileRows(items: space.favorites.map { .favorite($0) }, width: column)
                                .padding(.top, 24)
                                .reveal(appeared, delay: 0.03)
                        } else if !topSites.isEmpty {
                            section("Most visited") { TileRows(items: topSites.map { .site($0) }, width: column) }
                                .padding(.top, 26)
                                .reveal(appeared, delay: 0.03)
                        }
                        if !recent.isEmpty {
                            section("Jump back in") { RecentList(entries: recent) }
                                .padding(.top, 26)
                                .reveal(appeared, delay: 0.045)
                        }
                    }
                    .frame(width: column, alignment: .leading)
                    // The actions sit at the foot of the page while it fits, and scroll with it
                    // once the window is short.
                    Spacer(minLength: 28)
                    actions(space: space)
                        .reveal(appeared, delay: 0.06)
                }
                .padding(.leading, leading)
                // Clear of the background button in the corner.
                .padding(.trailing, 60)
                .padding(.top, 46)
                .padding(.bottom, 17)
                .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .topLeading)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .background {
                ZStack {
                    if wallpaper == .none {
                        NewTabBackground(theme: theme)
                        // No room beside the column in a narrow window.
                        KiteSky(theme: theme)
                            .opacity(min(max((geo.size.width - 640) / 120, 0), 1))
                    } else {
                        WallpaperView(wallpaper: wallpaper, theme: theme, seed: space?.id ?? Self.fallbackSeed)
                        WallpaperVeil(theme: theme)
                    }
                }
                .id(wallpaper)
                .transition(.opacity)
                .animation(.smooth(duration: 0.4), value: wallpaper)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let space { wallpaperMenu(space) }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: .down, action: startTyping)
        .onAppear {
            if !store.showsWelcome { focused = true }
            loadSuggestions(space)
            withAnimation(.easeOut(duration: 0.15)) { appeared = true }
        }
        .onChange(of: store.showsWelcome) { _, showing in if !showing { focused = true } }
        .onChange(of: store.isCommandBarOpen) { _, open in if !open, !store.showsWelcome { focused = true } }
        .onChange(of: Suggestions.Key(space: space, historyCount: pool.history.entries.count)) {
            loadSuggestions(space)
        }
    }

    // MARK: Header

    private func header(space: Space?) -> some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 0) {
                Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                ClockFace(date: context.date)
                    .padding(.top, 2)
                    .padding(.bottom, 6)
                    // The first digit's own side bearing, so the numerals line up with the text.
                    .padding(.leading, -5)
                // Says what the page is: this space, with nothing open in it.
                Group {
                    if let space, !store.isPrivate {
                        Text("\(Self.greeting(at: context.date)). Nothing is open in \(Text(space.name).fontWeight(.semibold)).")
                    } else {
                        Text("\(Self.greeting(at: context.date)).")
                    }
                }
                .font(.system(size: 15))
                .foregroundStyle(.primary.opacity(0.86))
                .lineLimit(1)
            }
        }
    }

    static func greeting(at date: Date, calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: date) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        case 17..<22: "Good evening"
        default: "Good night"
        }
    }

    // MARK: Search

    private var searchField: some View {
        Button { openCommandBar() } label: {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                Text("Search or enter address")
                    .font(.system(size: 15.5))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                KeyCap("⌘T")
            }
            .padding(.leading, 18)
            .padding(.trailing, 12)
            .frame(height: 50)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .help("Search, open a site, or switch tabs")
    }

    private func openCommandBar(typing text: String = "") {
        store.commandBarSeed = text
        store.isCommandBarOpen = true
    }

    /// The first key typed on the page opens the command bar with it.
    private func startTyping(_ press: KeyPress) -> KeyPress.Result {
        guard !store.showsWelcome, !store.isCommandBarOpen,
              press.modifiers.isDisjoint(with: [.command, .control, .option]),
              let character = press.characters.first,
              character.isLetter || character.isNumber || character.isPunctuation || character.isSymbol
        else { return .ignored }
        openCommandBar(typing: press.characters)
        return .handled
    }

    // MARK: Sections

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 10)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func actions(space: Space?) -> some View {
        HStack(spacing: 6) {
            if let closed = space?.recentlyClosed?.last {
                QuietAction(title: "Reopen \(Self.shortened(closed.title))", symbol: "arrow.uturn.backward") {
                    store.reopenLastClosedTab()
                }
            }
            QuietAction(title: "History", symbol: "clock") { openWindow(id: "history") }
            QuietAction(title: "New Space", symbol: "plus.square.on.square") {
                withAnimation(.snappy) { store.isCreatingSpace = true }
            }
            if !store.isPrivate {
                QuietAction(title: "Private Window", symbol: "eyeglasses") { openWindow(id: "private") }
            }
        }
        // The first one's text starts on the column's edge.
        .padding(.leading, -11)
    }

    /// A page title cut to fit a button beside three others.
    static func shortened(_ title: String, to limit: Int = 26) -> String {
        title.count > limit ? title.prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…" : title
    }

    // MARK: Wallpaper

    /// Seeds the wallpaper while no space is selected.
    private static let fallbackSeed = UUID(uuidString: "6A3F0C55-2B1E-4D8A-9C47-1E5B7F2D9A10")!

    private func wallpaperMenu(_ space: Space) -> some View {
        let selection = Binding<Wallpaper>(
            get: { space.resolvedWallpaper },
            set: { wallpaper in store.updateSpace(space.id) { $0.wallpaper = wallpaper } }
        )
        return Menu {
            Picker("Background", selection: selection) {
                ForEach(Wallpaper.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "paintbrush.pointed")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 34, height: 34)
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .glassEffect(.regular.interactive(), in: .circle)
        .help("Change this space's background")
        .padding(16)
    }

    // MARK: Suggestions

    private enum Suggestions {
        struct Key: Equatable {
            var spaceID: Space.ID?
            var favorites: [URL]
            var tabs: [URL]
            var historyCount: Int

            init(space: Space?, historyCount: Int) {
                spaceID = space?.id
                favorites = space?.favorites.map(\.url) ?? []
                tabs = space?.tabs.map(\.url) ?? []
                self.historyCount = historyCount
            }
        }
    }

    private func loadSuggestions(_ space: Space?) {
        guard let space, !store.isPrivate else {
            recent = []
            topSites = []
            return
        }
        let history = pool.history.history
        let shown = Set(space.favorites.map { History.site(of: $0.url) } + space.tabs.map { History.site(of: $0.url) })
        topSites = space.favorites.isEmpty ? history.topSites(profileID: space.profileID, excluding: shown, limit: 6) : []
        recent = history.recentSites(profileID: space.profileID,
                                     excluding: shown.union(topSites.map { History.site(of: $0.url) }), limit: 5)
    }
}

// MARK: - Pieces

/// The page's own colors: a light veil over the window's theme, so it still reads as the page,
/// with the space's color lighting the sky from the top right, where the kite flies.
private struct NewTabBackground: View {
    let theme: SpaceTheme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = theme.gradientColors
        ZStack {
            Rectangle().fill(.background).opacity(colorScheme == .dark ? 0.62 : 0.5)
            RadialGradient(colors: [theme.accent.opacity(0.4), .clear],
                           center: UnitPoint(x: 0.84, y: 0.08), startRadius: 0, endRadius: 640)
            LinearGradient(colors: [.clear, (colors.last ?? theme.accent).opacity(0.16)], startPoint: .top, endPoint: .bottom)
            if theme.grain > 0 {
                Grain.image.resizable(resizingMode: .tile).opacity(theme.grain * 0.2)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Over a wallpaper: the page's left fades a little toward the background, so the clock and
/// the list over it read on any colors.
private struct WallpaperVeil: View {
    let theme: SpaceTheme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let background = WallpaperPalette(theme: theme, isDark: colorScheme == .dark).background[0]
        RadialGradient(colors: [background.color(intensity: theme.intensity).opacity(colorScheme == .dark ? 0.5 : 0.6), .clear],
                       center: UnitPoint(x: 0.28, y: 0.42), startRadius: 0, endRadius: 640)
            .allowsHitTesting(false)
    }
}

/// The time in large light numerals, with its own two dots between the hours and the minutes.
private struct ClockFace: View {
    let date: Date

    var body: some View {
        let text = date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
        let parts = text.split(whereSeparator: { !$0.isNumber }).map(String.init)
        HStack(alignment: .center, spacing: 0) {
            if parts.count == 2 {
                numerals(parts[0])
                VStack(spacing: 26) {
                    Circle().frame(width: 7, height: 7)
                    Circle().frame(width: 7, height: 7)
                }
                .opacity(0.5)
                .frame(width: 24)
                numerals(parts[1])
            } else {
                // A locale that writes the time some other way.
                numerals(text)
            }
        }
        .animation(.snappy(duration: 0.3), value: text)
        .accessibilityElement()
        .accessibilityLabel(Text(date, format: .dateTime.hour().minute()))
    }

    private func numerals(_ text: String) -> some View {
        Text(text)
            // Proportional numerals: a thin 1 in a fixed-width cell leaves a hole beside it.
            .font(.system(size: 100, weight: .thin))
            .tracking(-3)
            .contentTransition(.numericText())
            .fixedSize()
    }
}

/// A kite in the space's sky, on a line that leaves the page at the bottom. Where it flies
/// tells the time of day: up from the left at six, highest in the early afternoon, down on
/// the right by nine in the evening; at night it rides low under a few stars. It sways in the
/// wind while the window is in use.
private struct KiteSky: View {
    let theme: SpaceTheme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState

    var body: some View {
        Group {
            if reduceMotion || activeState == .inactive {
                TimelineView(.everyMinute) { context in sky(at: context.date, wind: 0) }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    sky(at: context.date, wind: context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func sky(at date: Date, wind: Double) -> some View {
        // Paper lit by the sky: one panel in the space's color.
        let tint = colorScheme == .dark ? theme.accent.mix(with: .white, by: 0.62) : theme.accent
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minutes = Double((parts.hour ?? 12) * 60 + (parts.minute ?? 0))
        return Canvas { context, size in
            Self.draw(in: &context, size: size, minutes: minutes, wind: wind, tint: tint)
        }
    }

    /// Stars, as fractions of the page.
    private static let stars: [(x: Double, y: Double, radius: Double)] = [
        (0.567, 0.093, 1.1), (0.662, 0.205, 0.8), (0.739, 0.068, 1.3), (0.807, 0.264, 0.9),
        (0.881, 0.130, 1.0), (0.931, 0.332, 0.8), (0.778, 0.388, 1.0), (0.620, 0.332, 0.7),
        (0.955, 0.062, 1.2), (0.850, 0.466, 0.8), (0.707, 0.512, 0.7), (0.923, 0.553, 1.0),
    ]

    private static func draw(in context: inout GraphicsContext, size: CGSize, minutes: Double, wind s: Double, tint: Color) {
        let width = size.width, height = size.height
        let day = (minutes - 360) / 900                       // 0 at 06:00, 1 at 21:00
        let t = min(max(day, 0), 1)
        let night = min(max(day < 0 ? -day * 6 : (day - 1) * 6, 0), 1)
        let lift = sin(.pi * t) * (1 - night * 0.25)
        let kite = CGPoint(x: width * (0.66 + 0.25 * t) + sin(s * 0.7) * 5,
                           y: height * (0.44 - 0.30 * lift) + sin(s * 0.9 + 1) * 4)
        let anchor = CGPoint(x: width * 0.93, y: height + 6)   // where the line leaves the page
        let lean = atan2(anchor.x - kite.x, anchor.y - kite.y) * -0.55 + sin(s * 1.1) * 3 * .pi / 180
        let scale = 1.3 * min(1.2, max(1, width / 900))

        if night > 0 {
            var sky = context
            sky.opacity = night * 0.75
            for star in stars {
                let r = star.radius
                sky.fill(Path(ellipseIn: CGRect(x: star.x * width - r, y: star.y * height - r, width: r * 2, height: r * 2)), with: .foreground)
            }
        }

        // The line sags on its way down.
        var line = Path()
        line.move(to: CGPoint(x: kite.x, y: kite.y - 9))
        line.addQuadCurve(to: anchor, control: CGPoint(x: (kite.x + anchor.x) / 2 + 46, y: (kite.y + anchor.y) / 2 + 60))
        var string = context
        string.opacity = 0.5
        string.stroke(line, with: .foreground, lineWidth: 1)

        var paper = context
        paper.translateBy(x: kite.x, y: kite.y)
        paper.rotate(by: .radians(lean))
        paper.scaleBy(x: scale, y: scale)

        // The tail, with three bows, trailing in the wind.
        var tail = Path()
        tail.move(to: CGPoint(x: 0, y: 42))
        var points: [CGPoint] = []
        for i in 1...12 {
            let step = Double(i)
            let point = CGPoint(x: sin(step * 0.62 + s * 2.2) * (2 + step * 0.75) - step * 1.1, y: 42 + step * 6.5)
            tail.addLine(to: point)
            points.append(point)
        }
        var ribbon = paper
        ribbon.opacity = 0.6
        ribbon.stroke(tail, with: .foreground, style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
        for (index, at) in [3, 7, 11].enumerated() {
            let p = points[at]
            var bow = Path()
            bow.move(to: CGPoint(x: p.x - 5, y: p.y - 3))
            bow.addLine(to: CGPoint(x: p.x + 5, y: p.y + 3))
            bow.addLine(to: CGPoint(x: p.x + 5, y: p.y - 3))
            bow.addLine(to: CGPoint(x: p.x - 5, y: p.y + 3))
            bow.closeSubpath()
            paper.fill(bow, with: .color(index == 1 ? tint : .white))
        }

        func panel(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> Path {
            var path = Path()
            path.move(to: a); path.addLine(to: b); path.addLine(to: c); path.closeSubpath()
            return path
        }
        let top = CGPoint(x: 0, y: -36), right = CGPoint(x: 23, y: -7), left = CGPoint(x: -23, y: -7)
        let bottom = CGPoint(x: 0, y: 42), cross = CGPoint(x: 0, y: -7)
        paper.drawLayer { sail in
            sail.addFilter(.shadow(color: .black.opacity(0.16), radius: 5, x: 0, y: 3))
            sail.fill(panel(top, left, cross), with: .color(.white))
            sail.fill(panel(top, right, cross), with: .color(tint))
            sail.fill(panel(left, bottom, cross), with: .color(.white.opacity(0.86)))
            sail.fill(panel(right, bottom, cross), with: .color(tint.opacity(0.72)))
        }
        var spars = Path()
        spars.move(to: top); spars.addLine(to: bottom)
        spars.move(to: left); spars.addLine(to: right)
        paper.stroke(spars, with: .color(.black.opacity(0.28)), lineWidth: 0.9)
    }
}

/// A big site tile: a favorite, or a most visited site.
private enum TileItem: Identifiable {
    case favorite(Favorite), site(HistoryEntry)

    var id: String {
        switch self {
        case .favorite(let favorite): "fav-\(favorite.id)"
        case .site(let entry): "site-\(entry.id)"
        }
    }

    var url: URL {
        switch self {
        case .favorite(let favorite): favorite.tab?.url ?? favorite.url
        case .site(let entry): entry.url
        }
    }

    var title: String {
        switch self {
        case .favorite(let favorite): favorite.title
        case .site(let entry): Self.shortTitle(entry.title, url: entry.url)
        }
    }

    /// Page titles run long ("Inbox (3) - me@example.com - Gmail"); a tile shows the site's name.
    private static func shortTitle(_ title: String, url: URL) -> String {
        let parts = title.split(separator: " - ").map { $0.trimmingCharacters(in: .whitespaces) }
        if let last = parts.last, parts.count > 1, last.count <= 24 { return last }
        if title.count <= 18 { return title }
        return History.site(of: url)
    }
}

/// Tiles in rows from the column's left edge, as many to a row as fit.
private struct TileRows: View {
    let items: [TileItem]
    let width: CGFloat
    private static let spacing: CGFloat = 13

    var body: some View {
        let perRow = max(1, Int((width + Self.spacing) / (SiteTile.width + Self.spacing)))
        let rows = stride(from: 0, to: items.count, by: perRow).map { Array(items[$0..<min($0 + perRow, items.count)]) }
        GlassEffectContainer(spacing: Self.spacing) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(spacing: Self.spacing) {
                        ForEach(rows[i]) { SiteTile(item: $0) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SiteTile: View {
    let item: TileItem
    @Environment(BrowserStore.self) private var store
    @State private var hovering = false
    static let width: CGFloat = 62

    var body: some View {
        Button(action: open) {
            VStack(spacing: 7) {
                FaviconView(url: item.url, size: 26)
                    .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
                    .frame(width: 54, height: 54)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 17))
                    .offset(y: hovering ? -3 : 0)
                Text(item.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(hovering ? .primary : .secondary)
                    .lineLimit(1)
                    .frame(width: Self.width)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressShrinks())
        .onHover { hovering = $0 }
        .animation(.snappy(duration: 0.18), value: hovering)
        .help(item.url.absoluteString)
        .contextMenu {
            Button("Open in New Tab") { store.openTab(item.url, title: item.title) }
            Button("Copy Link") { copy(item.url) }
        }
    }

    private func open() {
        switch item {
        case .favorite(let favorite): store.selectFavorite(favorite.id)
        case .site(let entry): store.openTab(entry.url, title: entry.title)
        }
    }
}

/// Recently visited pages, one to a row, with a hairline between rows.
private struct RecentList: View {
    let entries: [HistoryEntry]
    @State private var hovered: HistoryEntry.ID?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                RecentRow(entry: entry, isHovered: hovered == entry.id)
                    .overlay(alignment: .top) {
                        // From the title to the row's end; none beside the row under the pointer.
                        if index > 0, hovered != entry.id, hovered != entries[index - 1].id {
                            Rectangle().fill(.primary.opacity(0.1)).frame(height: 1)
                                .padding(.leading, 39)
                                .padding(.trailing, 10)
                        }
                    }
                    .onHover { inside in
                        if inside { hovered = entry.id } else if hovered == entry.id { hovered = nil }
                    }
            }
        }
    }
}

private struct RecentRow: View {
    let entry: HistoryEntry
    let isHovered: Bool
    @Environment(BrowserStore.self) private var store

    var body: some View {
        Button { store.openTab(entry.url, title: entry.title) } label: {
            HStack(spacing: 11) {
                FaviconView(url: entry.url, size: 18)
                Text(entry.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(History.site(of: entry.url))
                    .lineLimit(1)
                    .layoutPriority(1)
                Text(entry.lastVisited, format: .relative(presentation: .named, unitsStyle: .abbreviated))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 62, alignment: .trailing)
            }
            .font(.system(size: 12))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(.primary.opacity(isHovered ? 0.08 : 0), in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(PressShrinks(scale: 0.985))
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .help(entry.url.absoluteString)
        .contextMenu {
            Button("Copy Link") { copy(entry.url) }
        }
    }
}

/// An action at the foot of the page: plain until the pointer is on it.
private struct QuietAction: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 11)
                .frame(height: 30)
                .background(.primary.opacity(hovering ? 0.08 : 0), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressShrinks(scale: 0.96))
        .foregroundStyle(hovering ? .primary : .secondary)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

/// A keyboard shortcut drawn as a key.
private struct KeyCap: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(.primary.opacity(0.07), in: .rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
    }
}

private struct PressShrinks: ButtonStyle {
    var scale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

private func copy(_ url: URL) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(url.absoluteString, forType: .string)
}

private extension View {
    /// Fades and rises into place when the page appears, each section a moment after the last.
    func reveal(_ shown: Bool, delay: Double) -> some View {
        opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 10)
            .animation(.smooth(duration: 0.5).delay(delay), value: shown)
    }
}
