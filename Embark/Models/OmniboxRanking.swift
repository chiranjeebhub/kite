import Foundation

/// One line of the ⌘T bar or of the sidebar address field's suggestions.
enum OmniboxResult: Identifiable, Equatable {
    case tab(BrowserTab), favorite(Favorite), history(HistoryEntry), action(BrowserAction), go(URL), search(String), suggestion(String)

    var id: String {
        switch self {
        case .tab(let t): "tab-\(t.id)"
        case .favorite(let f): "fav-\(f.id)"
        // By address: a site's home page is sometimes made up on the spot, with a new id each time.
        case .history(let h): "history-\(h.url)"
        case .action(let a): "action-\(a.id)"
        case .go(let u): "go-\(u)"
        case .search(let q): "search-\(q)"
        case .suggestion(let q): "suggestion-\(q)"
        }
    }

    /// The page this result opens, if it is one.
    var pageURL: URL? {
        switch self {
        case .tab(let t): t.url
        case .favorite(let f): f.url
        case .history(let h): h.url
        case .go(let u): u
        case .action, .search, .suggestion: nil
        }
    }
}

/// Text helpers shared by history matching and the address bar.
enum OmniboxText {
    /// "https://www.github.com/x/" → "github.com/x/": an address as people type it.
    static func address(fromLowercased text: String) -> String {
        var s = Substring(text)
        for scheme in ["https://", "http://"] where s.hasPrefix(scheme) {
            s = s.dropFirst(scheme.count)
            break
        }
        if s.hasPrefix("www.") { s = s.dropFirst(4) }
        return String(s)
    }

    /// The same address as `url`, as the address bar shows it: no scheme, "www." or lone trailing slash.
    static func displayAddress(_ url: URL) -> String {
        var text = address(fromLowercased: url.absoluteString)
        if text.hasSuffix("/") { text.removeLast() }
        return text
    }

    /// A key for telling two addresses apart: "http://www.x.com/" and "https://x.com" are the same page.
    static func pageKey(_ url: URL) -> String {
        var text = address(fromLowercased: url.absoluteString.lowercased())
        if text.hasSuffix("/") { text.removeLast() }
        return text
    }

    /// Byte substring search; both sides are already lowercased. UTF-8 matching byte for byte is
    /// matching character for character, so this holds for any script.
    static func contains(_ haystack: String, _ needle: String) -> Bool {
        var haystack = haystack
        var needle = needle
        return haystack.withUTF8 { h in
            needle.withUTF8 { n in
                guard !n.isEmpty else { return true }
                guard h.count >= n.count, let hb = h.baseAddress, let nb = n.baseAddress else { return false }
                return memmem(hb, h.count, nb, n.count) != nil
            }
        }
    }
}

/// How the ⌘T bar and the sidebar address field order what they suggest, after Chrome's
/// omnibox and Arc's command bar:
///
/// 1. The top line is what Return does. If what you type starts the address of a site or
///    page you go to often (or have typed before), that page, completed inline in the field
///    ("you" → youtube.com). Otherwise the address you typed, or a search for it.
/// 2. Pages: open tabs, favorites and history, best first, by how well they match (an address
///    that starts with what you typed beats a word in a title, which beats text somewhere in
///    the middle) and then by frecency: how often and how recently you went there.
/// 3. A search for what you typed and the search engine's suggestions.
/// 4. Actions like New Window, unless one is plainly what you're typing.
enum OmniboxRanking {
    // How well a page matches, before frecency. Far enough apart that frecency mostly orders
    // pages within a kind of match, but a site you live on can still outrank a once-visited
    // page whose address happens to start with the query.
    static let addressPrefix = 1000.0
    static let hostLabel = 750.0
    static let titleWord = 500.0
    static let pathWord = 350.0
    static let substring = 150.0
    static let frecencyWeight = 60.0
    /// Open tabs and favorites come before history that matches as well, as in Arc.
    static let tabBonus = 150.0
    static let favoriteBonus = 100.0

    struct Query {
        /// Lowercased words.
        let words: [String]
        /// The first word as an address prefix: no scheme or "www.".
        let addressWord: String
        /// For one word without a path: what a site's name must start with.
        let siteQuery: String?

        init(_ text: String) {
            words = text.lowercased().split(separator: " ").map(String.init)
            addressWord = OmniboxText.address(fromLowercased: words.first ?? "")
            siteQuery = words.count == 1 && !addressWord.isEmpty && !addressWord.contains("/") ? addressWord : nil
        }
    }

    /// A history page or a site's home page that matches, with its score.
    struct Match {
        var entry: HistoryEntry
        var match: Double
        var score: Double
        var visits: Int
        var typed: Int
        var isSiteHome: Bool
    }

    /// How well a page matches every word of the query: the weakest word decides. Zero when a
    /// word doesn't match at all. Short words only match at the start of an address, a host
    /// part, a title word or a path part, so "yo" doesn't bring up every page with "yo" inside.
    static func matchClass(_ query: Query, address: String, host: String, title: String, url: String) -> Double {
        var weakest = Double.infinity
        for (i, word) in query.words.enumerated() {
            var best = 0.0
            if i == 0, !query.addressWord.isEmpty, address.hasPrefix(query.addressWord) {
                best = addressPrefix
            } else if host.hasPrefix(word) || OmniboxText.contains(host, "." + word) {
                best = hostLabel
            } else if title.hasPrefix(word) || OmniboxText.contains(title, " " + word) {
                best = titleWord
            } else if OmniboxText.contains(url, "/" + word) || OmniboxText.contains(url, "=" + word)
                        || OmniboxText.contains(url, "-" + word) || OmniboxText.contains(url, "_" + word)
                        || OmniboxText.contains(url, "." + word) {
                best = pathWord
            } else if word.count >= 3, OmniboxText.contains(title, word) || OmniboxText.contains(url, word) {
                best = substring
            }
            if best == 0 { return 0 }
            weakest = min(weakest, best)
        }
        return weakest == .infinity ? 0 : weakest
    }

    /// How much you use a page, like Firefox's frecency: visits and typed visits (counted
    /// double, as in Chrome), discounted as they age.
    static func frecency(visits: Int, typed: Int, daysAgo: Double) -> Double {
        let days = max(0, daysAgo)
        let recency = days < 4 ? 1.0 : days < 14 ? 0.7 : days < 31 ? 0.5 : days < 90 ? 0.3 : 0.15
        return (log2(Double(max(visits, 0)) + 1) + 2 * log2(Double(max(typed, 0)) + 1)) * recency
    }

    /// Whether the top page is used enough to be completed into the field as you type, as
    /// Chrome does for addresses you've typed or visit often. One letter needs more than that.
    static func completesInline(_ match: Match, queryLength: Int) -> Bool {
        if queryLength <= 1 { return match.typed >= 1 || match.visits >= 5 }
        return match.typed >= 1 || match.visits >= 2
    }

    /// The field's text with `url` completed after what was typed, or nil if `url` doesn't
    /// start with it. Keeps the typed letters as typed and adds the rest of the address:
    /// "You" → "YouTube.com" is wrong, "You" → "Youtube.com" is what Chrome does.
    static func completion(of typed: String, with url: URL) -> String? {
        let lower = typed.lowercased()
        guard !lower.isEmpty, !lower.contains(" ") else { return nil }
        let display = OmniboxText.displayAddress(url)
        var forms = [display, "www." + display]
        let full = url.absoluteString
        forms.append(full.hasSuffix("/") && url.path() == "/" ? String(full.dropLast()) : full)
        for form in forms where form.count > typed.count && form.lowercased().hasPrefix(lower) {
            return typed + form.dropFirst(typed.count)
        }
        return nil
    }

    struct Limits {
        var pages = 4
        var suggestions = 4
        var actions = 3
    }

    struct Outcome: Equatable {
        var results: [OmniboxResult] = []
        /// The field's text with the top result's address completed after what was typed.
        var completion: String?
    }

    /// Everything the bar shows for `query`, best first. `typedURL` is the address the query
    /// reads as, if it reads as one.
    static func rank(query: String, typedURL: URL?, tabs: [BrowserTab], favorites: [Favorite],
                     history: [Match], suggestions: [String], suggestionsMatch: Bool,
                     actions: [BrowserAction], limits: Limits, allowsInline: Bool, now: Date = .now) -> Outcome {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return Outcome() }
        let parsed = Query(q)
        let nowTime = now.timeIntervalSinceReferenceDate

        struct Candidate {
            var result: OmniboxResult
            var key: String
            var site: String
            var score: Double
            var match: Double
            var history: Match?
        }

        // History's visits for pages that are also tabs or favorites, so they rank by use too.
        var historyByKey: [String: Match] = [:]
        for item in history {
            let key = OmniboxText.pageKey(item.entry.url)
            if let existing = historyByKey[key], existing.score >= item.score { continue }
            historyByKey[key] = item
        }

        var candidates: [Candidate] = []
        func pageMatch(_ url: URL, title: String) -> Double {
            let lowerURL = url.absoluteString.lowercased()
            let host = (url.host() ?? "").lowercased()
            return matchClass(parsed, address: OmniboxText.address(fromLowercased: lowerURL), host: host,
                              title: title.lowercased(), url: lowerURL)
        }
        for tab in tabs where tab.note == nil {
            let match = max(pageMatch(tab.url, title: tab.displayTitle), pageMatch(tab.url, title: tab.title))
            guard match > 0 else { continue }
            let key = OmniboxText.pageKey(tab.url)
            let known = historyByKey[key]
            let used = frecency(visits: known?.visits ?? 1, typed: known?.typed ?? 0,
                                daysAgo: (nowTime - tab.lastActive.timeIntervalSinceReferenceDate) / 86_400)
            candidates.append(Candidate(result: .tab(tab), key: key, site: History.site(of: tab.url),
                                        score: match + tabBonus + frecencyWeight * used, match: match, history: known))
        }
        for favorite in favorites {
            let match = pageMatch(favorite.url, title: favorite.title)
            guard match > 0 else { continue }
            let key = OmniboxText.pageKey(favorite.url)
            let known = historyByKey[key]
            let used = known.map { $0.score - $0.match } ?? 0
            candidates.append(Candidate(result: .favorite(favorite), key: key, site: History.site(of: favorite.url),
                                        score: match + favoriteBonus + used, match: match, history: known))
        }
        for item in history {
            candidates.append(Candidate(result: .history(item.entry), key: OmniboxText.pageKey(item.entry.url),
                                        site: History.site(of: item.entry.url), score: item.score, match: item.match,
                                        history: item))
        }
        // Best first; for the same page, a tab beats a favorite beats history (they were added
        // in that order, and the sort is stable).
        candidates.sort { $0.score > $1.score }

        var seen = Set<String>()
        var pages: [Candidate] = []
        for candidate in candidates where seen.insert(candidate.key).inserted {
            pages.append(candidate)
        }

        var out: [OmniboxResult] = []
        var completion: String?
        var topKey: String?

        // The top line: the best page whose address starts with what was typed and that's used
        // enough to complete inline; else the typed address (or its open tab); else a search.
        let inline: (page: Candidate, text: String)? = allowsInline && !q.contains(" ")
            ? pages.lazy.compactMap { page -> (page: Candidate, text: String)? in
                guard page.match == addressPrefix, let used = page.history ?? historyByKey[page.key],
                      completesInline(used, queryLength: q.count),
                      let url = page.result.pageURL, let text = Self.completion(of: q, with: url) else { return nil }
                return (page, text)
            }.first
            : nil
        if let inline {
            out.append(inline.page.result)
            completion = inline.text
            topKey = inline.page.key
        } else if let typedURL {
            let key = OmniboxText.pageKey(typedURL)
            let openTab = pages.first { page in
                if case .tab = page.result { return page.key == key }
                return false
            }
            out.append(openTab?.result ?? .go(typedURL))
            topKey = key
        } else {
            out.append(.search(q))
        }

        // Pages, at most two from any one site so one site doesn't fill the list.
        let strongActions = actions.filter { $0.title.lowercased().hasPrefix(q.lowercased()) && q.count >= 3 }
        var perSite: [String: Int] = [:]
        var added = 0
        for page in pages where added < limits.pages && page.key != topKey {
            let count = perSite[page.site, default: 0]
            guard count < 2 else { continue }
            perSite[page.site] = count + 1
            out.append(page.result)
            added += 1
        }
        // An action you're plainly typing ("new win…") comes before searches.
        for action in strongActions.prefix(limits.actions) { out.append(.action(action)) }

        if case .search = out.first {} else { out.append(.search(q)) }
        if suggestionsMatch {
            var shown = 0
            for item in suggestions where item.lowercased() != q.lowercased() && shown < limits.suggestions {
                out.append(.suggestion(item))
                shown += 1
            }
        }
        let shownActions = Set(strongActions.prefix(limits.actions).map(\.id))
        for action in actions.prefix(limits.actions) where !shownActions.contains(action.id) {
            out.append(.action(action))
        }
        return Outcome(results: out, completion: completion)
    }
}
