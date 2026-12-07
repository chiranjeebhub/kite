import SwiftUI

// The start page designs other than Kite (see StartPage, and NewTabPage for what they share).
// Each shows the same things its own way.

private enum StartClock {
    /// "12:04" (or the locale's way of writing it).
    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
    }
}

// MARK: - Minimal

/// The time and a search field in the middle of the page, the space's name in one corner, and
/// a small dock at the foot with a few pages to jump back into and the actions as icons.
struct MinimalStartPage: View {
    let content: StartPageContent
    let size: CGSize
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // Pages to jump back into; the favorites when there are none yet.
        let sites = content.recent.isEmpty ? Array(content.tiles) : content.recent.map { StartTile.site($0) }
        let shown = sites.prefix(size.width > 760 ? 3 : size.width > 560 ? 2 : 1)
        VStack(spacing: 0) {
            TimelineView(.everyMinute) { context in
                VStack(spacing: 6) {
                    Text(StartClock.time(context.date))
                        .font(.system(size: min(96, max(64, size.width * 0.12)), weight: .thin))
                        .tracking(-2)
                        .contentTransition(.numericText())
                    Text("\(NewTabPage.greeting(at: context.date)) · \(context.date, format: .dateTime.weekday(.wide).day().month(.wide))")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                }
            }
            Button(action: content.search) {
                HStack(spacing: 13) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 18, weight: .medium))
                    Text("Search or enter address")
                        .font(.system(size: 17))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    StartKeyCap("⌘T")
                }
                .foregroundStyle(.secondary)
                .padding(.leading, 24)
                .padding(.trailing, 16)
                .frame(height: 62)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .frame(maxWidth: 600)
            .padding(.top, 38)
            .help("Search, open a site, or switch tabs")
        }
        .padding(.horizontal, 40)
        // A little above the middle, where the eye rests.
        .offset(y: -34)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .reveal(content.appeared, delay: 0)
        .overlay(alignment: .topLeading) {
            if let space = content.space, size.height > 420 {
                HStack(spacing: 8) {
                    // Not the space's own color: a dark theme's is lost on its own page.
                    SpaceIconView(icon: space.icon, name: space.name, size: 13)
                        .foregroundStyle(.primary.opacity(0.7))
                    Text(content.isPrivate ? "Private" : space.name)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.86))
                        .lineLimit(1)
                }
                .padding(.horizontal, 14)
                .frame(height: 34)
                .glassEffect(.regular, in: .capsule)
                .padding(20)
                .reveal(content.appeared, delay: 0.03)
            }
        }
        .overlay(alignment: .bottom) {
            dock(sites: Array(shown))
                .padding(.bottom, 22)
                .reveal(content.appeared, delay: 0.045)
        }
        .background {
            ZStack {
                Rectangle().fill(.background).opacity(colorScheme == .dark ? 0.66 : 0.54)
                // One soft light from above the clock.
                RadialGradient(colors: [content.theme.accent.opacity(0.34), .clear],
                               center: UnitPoint(x: 0.5, y: 0.16), startRadius: 0, endRadius: 560)
                if content.theme.grain > 0 {
                    Grain.image.resizable(resizingMode: .tile).opacity(content.theme.grain * 0.2)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func dock(sites: [StartTile]) -> some View {
        HStack(spacing: 2) {
            ForEach(sites) { DockSite(tile: $0) }
            if !sites.isEmpty {
                Rectangle().fill(.primary.opacity(0.14)).frame(width: 1, height: 26).padding(.horizontal, 8)
            }
            ForEach(content.actions) { DockAction(action: $0) }
        }
        .padding(.horizontal, 10)
        .frame(height: 54)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }
}

/// A page in the dock: its icon and the site's name.
private struct DockSite: View {
    let tile: StartTile
    @Environment(BrowserStore.self) private var store
    @State private var hovering = false

    var body: some View {
        Button { tile.open(in: store) } label: {
            HStack(spacing: 9) {
                FaviconView(url: tile.url, size: 18)
                Text(NewTabPage.shortened(tile.title, to: 18))
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(.primary.opacity(hovering ? 1 : 0.84))
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background(.primary.opacity(hovering ? 0.09 : 0), in: .rect(cornerRadius: 11))
            .contentShape(.rect)
        }
        .buttonStyle(PressShrinks(scale: 0.96))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(tile.url.absoluteString)
        .contextMenu {
            Button("Open in New Tab") { store.openTab(tile.url, title: tile.title) }
            Button("Copy Link") { copyLink(tile.url) }
        }
    }
}

/// An action in the dock, as its icon; its name is the tooltip.
private struct DockAction: View {
    let action: StartAction
    @State private var hovering = false

    var body: some View {
        Button(action: action.run) {
            Image(systemName: action.symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(hovering ? .primary : .secondary)
                .frame(width: 36, height: 36)
                .background(.primary.opacity(hovering ? 0.09 : 0), in: .rect(cornerRadius: 11))
                .contentShape(.rect)
        }
        .buttonStyle(PressShrinks(scale: 0.94))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(action.title)
        .accessibilityLabel(action.title)
    }
}

// MARK: - Orbit

/// A dial in the middle of the page: the time and the search inside it, a marker going round
/// its rim with the hours, and the favorites in orbit around it.
struct OrbitStartPage: View {
    let content: StartPageContent
    let size: CGSize
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let height = max(size.height, 540)
        let ring = min(max(min(size.width * 0.26, (height - 250) * 0.4), 140), 250)
        let orbit = ring + 56
        let center = CGPoint(x: size.width / 2, y: min(max(orbit + 46, height * 0.43), max(orbit + 46, height - orbit - 150)))
        let tiles = Array(content.tiles.prefix(10))
        // Pages to jump back into go under the dial when there's room for them.
        let recentY = center.y + orbit + 64
        let showsRecent = !content.recent.isEmpty && recentY + 24 < height - 62
        ScrollView {
            ZStack {
                TimelineView(.everyMinute) { context in
                    ZStack {
                        OrbitDial(date: context.date, ring: ring, orbit: orbit, center: center,
                                  accent: colorScheme == .dark ? content.theme.accent.mix(with: .white, by: 0.45) : content.theme.accent)
                        middle(date: context.date, ring: ring)
                            .position(center)
                    }
                }
                ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                    let angle = -Double.pi / 2 + 2 * Double.pi * Double(index) / Double(tiles.count)
                    OrbitTile(tile: tile)
                        .position(x: center.x + orbit * cos(angle), y: center.y + orbit * sin(angle))
                }
                if showsRecent {
                    HStack(spacing: 8) {
                        Text("Jump back in")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.trailing, 4)
                        ForEach(content.recent.prefix(size.width > 900 ? 3 : 2)) { RecentChip(entry: $0) }
                    }
                    .position(x: size.width / 2, y: recentY)
                }
                HStack(spacing: 6) {
                    ForEach(content.actions) { QuietAction(action: $0) }
                }
                .position(x: size.width / 2, y: height - 32)
            }
            .frame(width: size.width, height: height)
            .reveal(content.appeared, delay: 0)
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .background {
            ZStack {
                Rectangle().fill(.background).opacity(colorScheme == .dark ? 0.62 : 0.5)
                // The dial glows from within.
                RadialGradient(colors: [content.theme.accent.opacity(0.34), .clear],
                               center: UnitPoint(x: 0.5, y: center.y / max(size.height, 1)), startRadius: 0, endRadius: orbit * 1.9)
                if content.theme.grain > 0 {
                    Grain.image.resizable(resizingMode: .tile).opacity(content.theme.grain * 0.2)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func middle(date: Date, ring: CGFloat) -> some View {
        let width = min(330, ring * 2 - 84)
        return VStack(spacing: 0) {
            Text(StartClock.time(date))
                .font(.system(size: min(64, ring * 0.3), weight: .light))
                .tracking(-1.5)
                .contentTransition(.numericText())
            Text(date, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.top, 2)
            Button(action: content.search) {
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13.5, weight: .medium))
                    Text(width > 270 ? "Search or enter address" : "Search")
                        .font(.system(size: 13.5))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if width > 200 { StartKeyCap("⌘T") }
                }
                .foregroundStyle(.secondary)
                .padding(.leading, 15)
                .padding(.trailing, 9)
                .frame(width: width, height: 42)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .padding(.top, 20)
            .help("Search, open a site, or switch tabs")
        }
    }
}

/// The dial's rim, its ticks, the favorites' orbit, and the two markers: one on the rim that
/// goes round with the hours, trailing the hours gone since twelve, and a small one inside it
/// for the minutes.
private struct OrbitDial: View {
    let date: Date
    let ring: CGFloat
    let orbit: CGFloat
    let center: CGPoint
    let accent: Color

    var body: some View {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minute = Double(parts.minute ?? 0), hour = Double((parts.hour ?? 0) % 12) + minute / 60
        Canvas { context, _ in
            func point(_ turn: Double, _ radius: CGFloat) -> CGPoint {
                let angle = -Double.pi / 2 + 2 * Double.pi * turn
                return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            }
            var rim = context
            rim.opacity = 0.16
            rim.stroke(Path(ellipseIn: CGRect(x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2)),
                       with: .foreground, lineWidth: 1)
            for tick in 0..<60 {
                let major = tick % 5 == 0
                var mark = Path()
                mark.move(to: point(Double(tick) / 60, ring - (major ? 8 : 3)))
                mark.addLine(to: point(Double(tick) / 60, ring))
                var ticks = context
                ticks.opacity = major ? 0.38 : 0.14
                ticks.stroke(mark, with: .foreground, lineWidth: 1)
            }
            var path = context
            path.opacity = 0.11
            path.stroke(Path(ellipseIn: CGRect(x: center.x - orbit, y: center.y - orbit, width: orbit * 2, height: orbit * 2)),
                        with: .foreground, style: StrokeStyle(lineWidth: 1, dash: [2, 7]))

            // The hours gone since twelve, and where the hour is now.
            var trail = Path()
            trail.addArc(center: center, radius: ring, startAngle: .radians(-.pi / 2),
                         endAngle: .radians(-.pi / 2 + 2 * .pi * hour / 12), clockwise: false)
            context.stroke(trail, with: .color(accent.opacity(0.75)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            let now = point(hour / 12, ring)
            context.drawLayer { marker in
                marker.addFilter(.shadow(color: accent.opacity(0.9), radius: 9))
                marker.fill(Path(ellipseIn: CGRect(x: now.x - 5.5, y: now.y - 5.5, width: 11, height: 11)), with: .color(accent))
            }
            let minutes = point(minute / 60, ring - 20)
            var small = context
            small.opacity = 0.7
            small.fill(Path(ellipseIn: CGRect(x: minutes.x - 3, y: minutes.y - 3, width: 6, height: 6)), with: .foreground)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A favorite in orbit: a round glass tile, with its name while the pointer is on it.
private struct OrbitTile: View {
    let tile: StartTile
    @Environment(BrowserStore.self) private var store
    @State private var hovering = false

    var body: some View {
        Button { tile.open(in: store) } label: {
            FaviconView(url: tile.url, size: 22)
                .frame(width: 46, height: 46)
                .glassEffect(.regular.interactive(), in: .circle)
                .scaleEffect(hovering ? 1.12 : 1)
        }
        .buttonStyle(PressShrinks())
        .overlay(alignment: .bottom) {
            if hovering {
                Text(tile.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .frame(height: 20)
                    .glassEffect(.regular, in: .capsule)
                    .offset(y: 26)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .onHover { hovering = $0 }
        .animation(.snappy(duration: 0.18), value: hovering)
        .zIndex(hovering ? 1 : 0)
        .help(tile.url.absoluteString)
        .contextMenu {
            Button("Open in New Tab") { store.openTab(tile.url, title: tile.title) }
            Button("Copy Link") { copyLink(tile.url) }
        }
    }
}

/// A page to jump back into, as a small glass capsule.
private struct RecentChip: View {
    let entry: HistoryEntry
    @Environment(BrowserStore.self) private var store

    var body: some View {
        Button { store.openTab(entry.url, title: entry.title) } label: {
            HStack(spacing: 7) {
                FaviconView(url: entry.url, size: 14)
                Text(NewTabPage.shortened(entry.title, to: 24))
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 11)
            .frame(height: 30)
            .contentShape(.capsule)
        }
        .buttonStyle(PressShrinks(scale: 0.96))
        .glassEffect(.regular.interactive(), in: .capsule)
        .help(entry.url.absoluteString)
        .contextMenu {
            Button("Copy Link") { copyLink(entry.url) }
        }
    }
}

// MARK: - Poster

/// The time as large as the page allows, in tall bold numerals over the space's colors, with
/// the rest set under it like the small print of a poster.
struct PosterStartPage: View {
    let content: StartPageContent
    let size: CGSize

    /// Seeds the colors behind the page while no space is selected.
    private static let fallbackSeed = UUID(uuidString: "6A3F0C55-2B1E-4D8A-9C47-1E5B7F2D9A10")!

    var body: some View {
        let margin = min(max(size.width * 0.055, 36), 84)
        let width = max(240, size.width - margin * 2)
        // Four tall numerals and a colon are about twice their size wide.
        let numerals = min(width / 2.05, max(150, size.height * 0.44), 440)
        let wide = width > 760
        let appeared = content.appeared
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TimelineView(.everyMinute) { context in
                    HStack(alignment: .top, spacing: 24) {
                        Text(StartClock.time(context.date))
                            .font(.system(size: numerals, weight: .bold).width(.compressed))
                            .tracking(-numerals * 0.012)
                            .foregroundStyle(LinearGradient(colors: [.primary.opacity(0.96), .primary.opacity(0.52)],
                                                            startPoint: .top, endPoint: .bottom))
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .fixedSize()
                            // The line's own space above and below the numerals.
                            .padding(.top, -numerals * 0.17)
                            .padding(.bottom, -numerals * 0.15)
                            .padding(.leading, -numerals * 0.02)
                        Spacer(minLength: 0)
                        if wide {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(context.date, format: .dateTime.weekday(.wide))
                                    .font(.system(size: 24, weight: .bold))
                                Text(context.date, format: .dateTime.day().month(.wide))
                                    .font(.system(size: 24, weight: .light))
                                StartGreeting(content: content, date: context.date)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 8)
                            }
                            .padding(.top, 6)
                        }
                    }
                }
                .reveal(appeared, delay: 0)
                Group {
                    searchField
                        .frame(maxWidth: 640)
                        .padding(.top, 30)
                    if wide {
                        HStack(alignment: .top, spacing: 44) {
                            if !content.tiles.isEmpty { tiles(width: min(width * 0.46, 452)) }
                            if !content.recent.isEmpty { recent.frame(maxWidth: 480) }
                        }
                        .padding(.top, 28)
                    } else {
                        if !content.tiles.isEmpty { tiles(width: min(width, 452)).padding(.top, 26) }
                        if !content.recent.isEmpty { recent.padding(.top, 24) }
                    }
                }
                .reveal(appeared, delay: 0.03)
                Spacer(minLength: 28)
                HStack(spacing: 6) {
                    ForEach(content.actions) { QuietAction(action: $0) }
                }
                .padding(.leading, -11)
                .reveal(appeared, delay: 0.06)
            }
            .frame(width: width, alignment: .leading)
            .padding(.leading, margin)
            .padding(.top, max(34, margin * 0.7))
            .padding(.bottom, 17)
            .frame(maxWidth: .infinity, minHeight: size.height, alignment: .topLeading)
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .background {
            ZStack {
                WallpaperView(wallpaper: .aurora, theme: content.theme, seed: content.space?.id ?? Self.fallbackSeed)
                WallpaperVeil(theme: content.theme)
            }
            .allowsHitTesting(false)
        }
    }

    private var searchField: some View {
        Button(action: content.search) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                Text("Search or enter address")
                    .font(.system(size: 16, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 8)
                StartKeyCap("⌘T")
            }
            .foregroundStyle(.secondary)
            .padding(.leading, 20)
            .padding(.trailing, 13)
            .frame(height: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        .help("Search, open a site, or switch tabs")
    }

    private func tiles(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(content.tilesTitle ?? "Favorites")
            TileRows(items: content.tiles, width: width)
        }
        .frame(width: width, alignment: .leading)
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Jump back in").padding(.leading, 10)
            RecentList(entries: content.recent)
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.primary.opacity(0.8))
    }
}

// MARK: - Console

/// A terminal: a prompt to search from, and the favorites, recent pages and actions as its
/// output, in the system's monospaced face.
struct ConsoleStartPage: View {
    let content: StartPageContent
    let size: CGSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var accent: Color {
        colorScheme == .dark ? content.theme.accent.mix(with: .white, by: 0.42) : content.theme.accent.mix(with: .black, by: 0.18)
    }

    var body: some View {
        let leading = min(max(46, size.width * 0.07), 110)
        let column = max(240, min(700, size.width - leading - 70))
        let appeared = content.appeared
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .reveal(appeared, delay: 0)
                prompt
                    .padding(.top, 30)
                    .reveal(appeared, delay: 0.015)
                if !content.tiles.isEmpty {
                    comment(content.tilesTitle?.lowercased() ?? "favorites")
                        .padding(.top, 34)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 4, alignment: .leading)], alignment: .leading, spacing: 2) {
                        ForEach(content.tiles) { ConsoleSite(tile: $0, accent: accent) }
                    }
                    .padding(.top, 6)
                    .reveal(appeared, delay: 0.03)
                }
                if !content.recent.isEmpty {
                    comment("recent")
                        .padding(.top, 28)
                    VStack(spacing: 2) {
                        ForEach(content.recent) { ConsoleRecent(entry: $0, accent: accent) }
                    }
                    .padding(.top, 6)
                    .reveal(appeared, delay: 0.045)
                }
                Spacer(minLength: 30)
                HStack(spacing: 4) {
                    ForEach(content.actions) { ConsoleCommand(action: $0, accent: accent) }
                }
                .padding(.leading, -8)
                .reveal(appeared, delay: 0.06)
            }
            .font(.system(size: 13, design: .monospaced))
            .frame(width: column, alignment: .leading)
            .padding(.leading, leading)
            .padding(.top, 50)
            .padding(.bottom, 17)
            .frame(maxWidth: .infinity, minHeight: size.height, alignment: .topLeading)
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .background {
            ZStack {
                Rectangle().fill(.background).opacity(colorScheme == .dark ? 0.82 : 0.74)
                LinearGradient(colors: [content.theme.accent.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .center)
                if content.theme.grain > 0 {
                    Grain.image.resizable(resizingMode: .tile).opacity(content.theme.grain * 0.2)
                }
            }
            .allowsHitTesting(false)
        }
    }

    /// "kite@personal" and the date and time, as a shell would greet you.
    private var header: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 0) {
                    Text("kite").foregroundStyle(accent).fontWeight(.semibold)
                    Text("@\(host)")
                    Spacer(minLength: 16)
                    Text("\(context.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))  \(StartClock.time(context.date))")
                        .foregroundStyle(.secondary)
                }
                StartGreeting(content: content, date: context.date)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The space's name as a host name.
    private var host: String {
        guard let name = content.space?.name, !content.isPrivate else { return "private" }
        let words = name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        return words.isEmpty ? "kite" : words.joined(separator: "-")
    }

    private var prompt: some View {
        Button(action: content.search) {
            HStack(spacing: 12) {
                Text("❯").foregroundStyle(accent).fontWeight(.bold)
                Text("Search or enter address").foregroundStyle(.secondary).lineLimit(1)
                // The cursor, blinking as it waits.
                TimelineView(.periodic(from: .now, by: 0.55)) { context in
                    let on = reduceMotion || Int(context.date.timeIntervalSinceReferenceDate / 0.55) % 2 == 0
                    Rectangle().fill(accent).frame(width: 11, height: 24).opacity(on ? 0.9 : 0)
                }
                Spacer(minLength: 0)
            }
            .font(.system(size: 21, design: .monospaced))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Search, open a site, or switch tabs")
    }

    private func comment(_ text: String) -> some View {
        Text("# \(text)").foregroundStyle(.tertiary)
    }
}

/// A row of the console's output: lit in the space's color under the pointer.
private struct ConsoleRow<Label: View>: View {
    let accent: Color
    let action: () -> Void
    @ViewBuilder let label: (Bool) -> Label
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label(hovering)
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(accent.opacity(hovering ? 0.24 : 0), in: .rect(cornerRadius: 5))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct ConsoleSite: View {
    let tile: StartTile
    let accent: Color
    @Environment(BrowserStore.self) private var store

    var body: some View {
        ConsoleRow(accent: accent) { tile.open(in: store) } label: { _ in
            HStack(spacing: 9) {
                FaviconView(url: tile.url, size: 14)
                Text(tile.title).lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .padding(.leading, -8)
        .help(tile.url.absoluteString)
        .contextMenu {
            Button("Open in New Tab") { store.openTab(tile.url, title: tile.title) }
            Button("Copy Link") { copyLink(tile.url) }
        }
    }
}

private struct ConsoleRecent: View {
    let entry: HistoryEntry
    let accent: Color
    @Environment(BrowserStore.self) private var store

    var body: some View {
        ConsoleRow(accent: accent) { store.openTab(entry.url, title: entry.title) } label: { _ in
            HStack(spacing: 12) {
                Text(Self.stamp(entry.lastVisited))
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .leading)
                Text(entry.title).lineLimit(1)
                Spacer(minLength: 8)
                Text(History.site(of: entry.url))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
        }
        .padding(.leading, -8)
        .help(entry.url.absoluteString)
        .contextMenu {
            Button("Copy Link") { copyLink(entry.url) }
        }
    }

    /// When it was visited, the way `ls -l` dates a file: the time today, the day this week,
    /// the date before that.
    static func stamp(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return StartClock.time(date) }
        if let days = calendar.dateComponents([.day], from: date, to: now).day, days < 6 {
            return date.formatted(.dateTime.weekday(.abbreviated))
        }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}

private struct ConsoleCommand: View {
    let action: StartAction
    let accent: Color

    var body: some View {
        ConsoleRow(accent: accent, action: action.run) { hovering in
            HStack(spacing: 7) {
                Text("$").foregroundStyle(accent)
                Text(action.title.lowercased()).lineLimit(1)
            }
            .font(.system(size: 12.5, design: .monospaced))
            .foregroundStyle(hovering ? .primary : .secondary)
        }
    }
}
