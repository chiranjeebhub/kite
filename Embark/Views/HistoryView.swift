import SwiftUI

/// ⌘Y: every page visited in a profile, by day, with search. A page of its own in the tab list
/// (or a window, in the Kite app), laid out like Chrome's and Arc's History: the title and a
/// search field along the top, what there is to choose down the left, and a card for each day
/// with a row for each page. Opening one brings it up as a tab in a space that uses the same
/// profile, so it's signed in the same way.
struct HistoryView: View {
    /// True as a tab's page in the browser window; false in a window of its own.
    var isPage = false
    @Environment(BrowserStore.self) private var store
    @Environment(PagePool.self) private var pool
    @Environment(\.colorScheme) private var colorScheme
    @State private var query = ""
    @State private var profileID: Profile.ID?
    @State private var selection: Set<HistoryEntry.ID> = []
    @State private var confirmsClear = false
    /// Computed only when query, profile, or history changes — not on every row selection click.
    @State private var entries: [HistoryEntry] = []
    @State private var dayGroups: [(day: Date, entries: [HistoryEntry])] = []
    @FocusState private var searching: Bool

    private static let sideWidth: CGFloat = 248

    var body: some View {
        let activeProfile = currentProfileID
        GeometryReader { geo in
            // The side column goes when the page is narrow; what's in it is in the top bar's menu.
            let wide = geo.size.width >= 720
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.85))
                        Text("History")
                            .font(.system(size: 21, weight: .semibold))
                    }
                    .padding(.leading, 22)
                    .frame(width: wide ? Self.sideWidth : nil, alignment: .leading)
                    .padding(.trailing, wide ? 0 : 16)
                    if selection.isEmpty { searchField } else { selectionBar }
                    if !wide { compactMenu.padding(.leading, 8) }
                }
                .padding(.trailing, 24)
                .frame(height: 64)
                HStack(alignment: .top, spacing: 0) {
                    if wide {
                        side
                            .frame(width: Self.sideWidth, alignment: .leading)
                    }
                    list
                }
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear { refreshEntries() }
        .onChange(of: query) { refreshEntries() }
        .onChange(of: activeProfile) { selection = []; refreshEntries() }
        .onChange(of: pool.history.revision) { refreshEntries() }
        .onDeleteCommand { remove(selection) }
        .confirmationDialog("Clear history for \(profileName)?", isPresented: $confirmsClear) {
            Button("Last Hour", role: .destructive) { clear(since: .now.addingTimeInterval(-3600)) }
            Button("Today", role: .destructive) { clear(since: Calendar.current.startOfDay(for: .now)) }
            Button("All History", role: .destructive) { clear(since: nil) }
        } message: {
            Text("Cookies and logins stay. Only the list of visited pages is cleared.")
        }
        .frame(minWidth: 520, minHeight: 400)
        .navigationTitle("History")
    }

    // MARK: Top bar

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Search history", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($searching)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 38)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.06), in: .capsule)
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .onTapGesture { searching = true }
    }

    /// In place of the search field while rows are ticked.
    private var selectionBar: some View {
        HStack(spacing: 10) {
            Button { selection = [] } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Cancel")
            Text("\(selection.count) selected")
                .font(.system(size: 14, weight: .medium))
            Spacer(minLength: 12)
            Button("Open") { open(selection) }
            Button("Delete", role: .destructive) { remove(selection) }
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .frame(height: 38)
        .background(Color.accentColor.opacity(colorScheme == .dark ? 0.3 : 0.14), in: .capsule)
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The side column's choices, for a page too narrow to show it.
    private var compactMenu: some View {
        Menu {
            profilePicker
            Divider()
            Button("Clear History…") { confirmsClear = true }
        } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 16))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var profilePicker: some View {
        Picker("Profile", selection: Binding(get: { currentProfileID }, set: { profileID = $0 })) {
            ForEach(store.profiles) { profile in Text(profile.name).tag(Optional(profile.id)) }
        }
        .pickerStyle(.inline)
    }

    // MARK: Side

    private var side: some View {
        VStack(alignment: .leading, spacing: 2) {
            SideRow(title: "Kite history", symbol: "clock.arrow.circlepath", isSelected: true) {}
            // Whose history: each profile keeps its own.
            if store.profiles.count > 1 {
                Text("Profile")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 2)
                ForEach(store.profiles) { profile in
                    SideRow(title: profile.name, symbol: "person.crop.circle", isSelected: false,
                            isChecked: profile.id == currentProfileID) {
                        profileID = profile.id
                    }
                }
                Divider().padding(.vertical, 8).padding(.leading, 24).padding(.trailing, 12)
            }
            SideRow(title: "Clear history…", symbol: "trash", isSelected: false) { confirmsClear = true }
        }
        .padding(.top, 8)
        .padding(.trailing, 10)
    }

    // MARK: List

    @ViewBuilder private var list: some View {
        if entries.isEmpty {
            ContentUnavailableView(query.isEmpty ? "No History" : "No Results",
                                   systemImage: query.isEmpty ? "clock" : "magnifyingglass",
                                   description: Text(query.isEmpty ? "Pages you visit show up here." : "Nothing matches \u{201C}\(query)\u{201D}."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 18) {
                    if query.isEmpty {
                        ForEach(dayGroups, id: \.day) { group in
                            DayCard(title: Self.dayTitle(group.day)) {
                                rows(group.entries, showsGaps: true)
                            }
                        }
                    } else {
                        DayCard(title: "Found \(entries.count) for \u{201C}\(query)\u{201D}") {
                            rows(entries, showsGaps: false)
                        }
                    }
                }
                .padding(.leading, 8)
                .padding(.trailing, 24)
                .padding(.top, 10)
                .padding(.bottom, 28)
                .frame(maxWidth: 1260, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func rows(_ entries: [HistoryEntry], showsGaps: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                // A stroke between visits more than a quarter of an hour apart, as Chrome draws.
                if showsGaps, index > 0, entries[index - 1].lastVisited.timeIntervalSince(entry.lastVisited) > 15 * 60 {
                    Rectangle().fill(.primary.opacity(0.28)).frame(width: 1, height: 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 74)
                        .frame(height: 16)
                }
                HistoryRow(entry: entry, showsDate: !showsGaps, isSelected: selection.contains(entry.id)) {
                    if selection.contains(entry.id) { selection.remove(entry.id) } else { selection.insert(entry.id) }
                } open: {
                    open([entry.id])
                } copy: {
                    copy([entry.id])
                } moreFromSite: {
                    query = entry.url.host() ?? query
                } remove: {
                    remove([entry.id])
                }
            }
        }
    }

    // MARK: Actions

    /// The picked profile, or the current space's.
    private var currentProfileID: Profile.ID? {
        profileID ?? (pool.store ?? store).selectedSpace?.profileID ?? store.profiles.first?.id
    }

    private var profileName: String {
        store.profiles.first { $0.id == currentProfileID }?.name ?? "this profile"
    }

    private func entries(_ ids: Set<HistoryEntry.ID>) -> [HistoryEntry] {
        pool.history.entries.filter { ids.contains($0.id) }
    }

    private func open(_ ids: Set<HistoryEntry.ID>) {
        let picked = entries(ids)
        guard let profile = picked.first?.profileID else { return }
        // The browser window in front, rather than this window's own store.
        let store = pool.store ?? self.store
        if store.selectedSpace?.profileID != profile, let space = store.spaces(using: profile).first {
            store.selectSpace(space.id)
        }
        for entry in picked { store.openTab(entry.url, title: entry.title) }
        selection = []
        guard !isPage else { return }
        NSApp.windows.first { $0.identifier?.rawValue.hasPrefix("history") != true && $0.isVisible && $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
    }

    private func copy(_ ids: Set<HistoryEntry.ID>) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(entries(ids).map(\.url.absoluteString).joined(separator: "\n"), forType: .string)
    }

    private func remove(_ ids: Set<HistoryEntry.ID>) {
        guard !ids.isEmpty else { return }
        pool.history.remove(ids)
        selection.subtract(ids)
    }

    private func refreshEntries() {
        let found = pool.history.search(query, profileID: currentProfileID, limit: query.isEmpty ? 2_000 : 500)
        entries = found
        dayGroups = query.isEmpty ? History.byDay(found) : []
        selection.formIntersection(Set(found.map(\.id)))
    }

    private func clear(since date: Date?) {
        pool.history.clear(since: date, profileID: currentProfileID)
        selection = []
    }

    /// "Today - Monday, 7 December 2026", "Yesterday - …", then the date alone.
    static func dayTitle(_ day: Date, calendar: Calendar = .current) -> String {
        let date = day.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        if calendar.isDateInToday(day) { return "Today - \(date)" }
        if calendar.isDateInYesterday(day) { return "Yesterday - \(date)" }
        return date
    }
}

/// A choice in the side column: lit, with a round right end, when it's the one shown.
private struct SideRow: View {
    let title: String
    let symbol: String
    let isSelected: Bool
    var isChecked = false
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 15))
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if isChecked {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                }
            }
            .foregroundStyle(isSelected ? Color.accentColor : .primary.opacity(0.86))
            .padding(.leading, 24)
            .padding(.trailing, 16)
            .frame(height: 40)
            .background(fill, in: UnevenRoundedRectangle(bottomTrailingRadius: 20, topTrailingRadius: 20))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }

    private var fill: Color {
        if isSelected { return Color.accentColor.opacity(colorScheme == .dark ? 0.26 : 0.13) }
        return .primary.opacity(hovering ? 0.06 : 0)
    }
}

/// A day's visits (or a search's results) on a card of their own.
private struct DayCard<Rows: View>: View {
    let title: String
    @ViewBuilder let rows: Rows
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 18)
            rows
        }
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.055) : Color.white)
                .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.16), radius: 3, y: 1)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.primary.opacity(colorScheme == .dark ? 0.1 : 0.07))
        }
    }
}

/// A visit: a box to tick, when, the page's icon, title and site, and a menu of what to do
/// with it.
private struct HistoryRow: View {
    let entry: HistoryEntry
    /// A search's results are from any day.
    let showsDate: Bool
    let isSelected: Bool
    let toggle: () -> Void
    let open: () -> Void
    let copy: () -> Void
    let moreFromSite: () -> Void
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: toggle) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 16))
                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.62)))
                    .frame(width: 30, height: 30)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.leading, 17)
            .help(isSelected ? "Deselect" : "Select")
            Text(entry.lastVisited, format: showsDate ? .dateTime.day().month(.abbreviated).hour().minute() : .dateTime.hour().minute())
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .frame(width: showsDate ? 132 : 92, alignment: .leading)
                .padding(.leading, 9)
            Button(action: open) {
                HStack(spacing: 14) {
                    FaviconView(url: entry.url, size: 16)
                    Text(entry.title.isEmpty ? entry.url.absoluteString : entry.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .underline(hovering, color: .primary.opacity(0.5))
                    Text(entry.url.host() ?? "")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .layoutPriority(-1)
                        .padding(.leading, -5)
                    Spacer(minLength: 0)
                }
                // The whole of the row between the time and the menu, not only the text's height.
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(entry.url.absoluteString)
            Menu {
                actions
            } label: {
                Image(systemName: "ellipsis")
                    .rotationEffect(.degrees(90))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.7))
                    .frame(width: 30, height: 30)
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(.trailing, 14)
            .help("Actions")
        }
        .frame(height: 36)
        .background(.primary.opacity(isSelected ? 0.07 : hovering ? 0.04 : 0))
        .onHover { hovering = $0 }
        .contextMenu { actions }
    }

    @ViewBuilder private var actions: some View {
        Button("Open in New Tab", action: open)
        Button("Copy Link", action: copy)
        Button("More from This Site", action: moreFromSite)
        Divider()
        Button("Remove from History", role: .destructive, action: remove)
    }
}
