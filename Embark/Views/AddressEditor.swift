import SwiftUI

/// Where the sidebar's address pill is, so the address editor can open right over it.
struct AddressPillBoundsKey: SwiftUI.PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    /// During a space swipe both spaces' pills report; the selected space's comes first.
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Clicking the sidebar's address opens this over the pill, as in Arc: the full address,
/// selected so typing replaces it, and suggestions below once you type. Return loads the page
/// in the current tab; ⌘T is still the way to a new one.
struct AddressEditor: View {
    @Environment(BrowserStore.self) private var store
    @Environment(PagePool.self) private var pool
    @Environment(\.openSettings) private var openSettings
    /// What was typed; results are found for this.
    @State private var query: String
    /// The field's text: what was typed, plus an address completed inline after it.
    @State private var fieldText: String
    @State private var autocomplete: InlineAutocomplete
    /// The address the editor opened with; suggestions show once the text differs from it.
    private let original: String
    @State private var highlighted = 0
    @State private var suggestionBatch = Omnibox.SuggestionBatch()
    @State private var results: [OmniboxResult] = []
    @FocusState private var focused: Bool
    /// While the field is still taking the keyboard from the page (see the task below).
    @State private var settling = true

    init(url: URL?) {
        original = url?.absoluteString ?? ""
        _query = State(initialValue: original)
        _fieldText = State(initialValue: original)
        _autocomplete = State(initialValue: InlineAutocomplete(typed: original))
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }
    private var showsResults: Bool { !trimmed.isEmpty && query != original && !results.isEmpty }

    var body: some View {
        let accent = store.selectedSpace?.accent ?? .accentColor
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                TextField("Search or Enter URL…", text: $fieldText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($focused)
                    .onSubmit(submit)
                if !fieldText.isEmpty {
                    Button { fieldText = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear")
                }
            }
            // Lines the text up with the pill's, which sits 4pt inside this card.
            .padding(.leading, 12)
            .padding(.trailing, 9)
            .frame(height: 34)

            if showsResults {
                Divider().opacity(0.6).padding(.horizontal, 6)
                VStack(spacing: 1) {
                    ForEach(Array(results.prefix(8).enumerated()), id: \.element.id) { index, result in
                        OmniboxRow(result: result, isHighlighted: index == highlighted, accent: accent, compact: true)
                            .equatable()
                            .onTapGesture { activate(result) }
                    }
                }
                .padding(.vertical, 5)
            }
        }
        .padding(4)
        .background {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor).opacity(0.78))
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 13, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(accent.opacity(0.55), lineWidth: 1.5)
        }
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
        .animation(.easeOut(duration: 0.09), value: showsResults)
        .onAppear { focused = true }
        .task {
            // The web page often has the keyboard, and the field's focus request loses to it (as
            // with the command bar). Take the keyboard from the page and ask again, until the
            // field really has it. Losing focus only closes the editor once that's settled.
            for delay in [0, 60, 200] {
                try? await Task.sleep(for: .milliseconds(delay))
                let window = store.hostWindow ?? NSApp.keyWindow
                if window?.firstResponder is NSTextView { break }
                window?.makeFirstResponder(nil)
                focused = false
                focused = true
            }
            // Only once the field really has the keyboard does losing it close the editor;
            // if it never gets it, the editor stays until it's clicked into or dismissed.
            for _ in 0..<10 {
                try? await Task.sleep(for: .milliseconds(100))
                if (store.hostWindow ?? NSApp.keyWindow)?.firstResponder is NSTextView {
                    settling = false
                    return
                }
            }
        }
        // Clicking the page, or anywhere that takes the keyboard, puts the address back.
        .onChange(of: focused) { _, isFocused in if !isFocused, !settling { end() } }
        .onChange(of: store.selectedTab?.id) { end() }
        .onChange(of: store.selectedSpaceID) { end() }
        .onChange(of: fieldText) { _, text in
            guard autocomplete.fieldChanged(to: text) else { return }
            highlighted = 0
            query = text
            refresh()
        }
        .onChange(of: suggestionBatch) { refresh() }
        .task(id: query) {
            guard query != original,
                  let fetched = await Omnibox.suggestions(for: query, isPrivate: store.isPrivate) else { return }
            suggestionBatch = Omnibox.SuggestionBatch(query: trimmed, items: fetched)
        }
        .onKeyPress(.downArrow) {
            highlighted = min(highlighted + 1, max(min(results.count, 8) - 1, 0))
            return .handled
        }
        .onKeyPress(.upArrow) { highlighted = max(highlighted - 1, 0); return .handled }
        .onKeyPress(.escape) { end(); return .handled }
    }

    private func refresh() {
        let outcome = Omnibox.outcome(for: query, sources: .addressField, store: store, pool: pool,
                                      suggestions: suggestionBatch.items, suggestionsQuery: suggestionBatch.query,
                                      allowsInline: autocomplete.allowsInline && query != original)
        results = outcome.results
        if let text = autocomplete.apply(outcome.completion) {
            fieldText = text
            if let completed = autocomplete.completed {
                InlineAutocomplete.selectCompletion(typed: autocomplete.typed, completed: completed)
            }
        }
    }

    private func submit() {
        if showsResults, results.indices.contains(highlighted) {
            activate(results[highlighted])
        } else if let url = Omnibox.url(from: trimmed) {
            if !store.isPrivate { pool.history.recordTyped(url) }
            load(url)
        } else if !trimmed.isEmpty, let url = SearchEngine.current().url(searching: trimmed) {
            load(url)
        } else {
            end()
        }
    }

    private func activate(_ result: OmniboxResult) {
        switch result {
        case .tab(let tab): store.selectTab(tab.id)
        case .favorite(let fav): store.selectFavorite(fav.id)
        case .history(let entry):
            if !store.isPrivate { pool.history.recordTyped(entry.url) }
            load(entry.url)
        case .go(let url):
            if !store.isPrivate { pool.history.recordTyped(url) }
            load(url)
        default: if let url = Omnibox.destination(of: result) { load(url) }
        }
        end()
    }

    /// Loads `url` in place of the current page. With no page open, it opens a tab.
    private func load(_ url: URL) {
        // Kite's engine has no chrome:// pages; these open the matching Settings page.
        if let pane = SettingsPane.forChromeURL(url) {
            end()
            openSettings(pane)
            return
        }
        if let tab = store.selectedTab {
            if let page = pool.existingPage(for: tab.id) {
                page.load(url)
            } else {
                store.updateTab(tab.id, title: nil, url: url)
            }
        } else {
            store.openTab(url)
        }
        end()
    }

    private func end() {
        store.isEditingAddress = false
    }
}
