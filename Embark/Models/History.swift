import Foundation

/// A page you visited. Visits to the same address in the same profile share one entry.
struct HistoryEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var url: URL
    var title: String
    var profileID: Profile.ID
    var lastVisited: Date
    var visitCount = 1
}

extension History {
    /// What the History page's tab has for an address; no page is ever loaded for it.
    static let pageURL = URL(string: "embark://history")!
}

/// Pages visited, newest first, kept per profile.
struct History: Codable {
    private(set) var entries: [HistoryEntry] = []

    /// Precomputed lowercase fields kept in lockstep with `entries` (not saved to JSON),
    /// so searching 20,000 pages never allocates or lowercases strings per keystroke.
    private struct EntryMeta {
        var titleLower: String
        var urlLower: String
        var hostLower: String
        var site: String
        /// The address without its scheme or "www.", as typed into the address bar: "github.com/x".
        var addressLower: String
        var titleIsASCII: Bool
        var urlIsASCII: Bool

        init(_ entry: HistoryEntry) {
            let titleLower = entry.title.lowercased()
            let urlLower = entry.url.absoluteString.lowercased()
            let hostLower = (entry.url.host() ?? "").lowercased()
            let site: String
            if hostLower.isEmpty {
                site = urlLower.hasPrefix("www.") ? String(urlLower.dropFirst(4)) : urlLower
            } else {
                site = hostLower.hasPrefix("www.") ? String(hostLower.dropFirst(4)) : hostLower
            }
            self.titleLower = titleLower
            self.urlLower = urlLower
            self.hostLower = hostLower
            self.site = site
            self.addressLower = OmniboxText.address(fromLowercased: urlLower)
            self.titleIsASCII = titleLower.utf8.allSatisfy { $0 < 128 }
            self.urlIsASCII = urlLower.utf8.allSatisfy { $0 < 128 }
        }
    }

    private struct VisitKey: Hashable {
        let url: URL
        let profileID: Profile.ID
    }

    private var meta: [EntryMeta] = []
    private var knownKeys: Set<VisitKey> = []

    /// How many times each site (host without "www.") was opened by typing its address or
    /// picking it in the address bar or ⌘T, like Chrome's typed count: those sites are the
    /// ones the bar completes inline.
    private(set) var typedSites: [String: Int] = [:]

    enum CodingKeys: String, CodingKey {
        case entries, typedSites
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        entries = try container.decodeIfPresent([HistoryEntry].self, forKey: .entries) ?? []
        typedSites = (try? container.decodeIfPresent([String: Int].self, forKey: .typedSites)) ?? [:]
        rebuildIndex()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(entries, forKey: .entries)
        if !typedSites.isEmpty { try container.encode(typedSites, forKey: .typedSites) }
    }

    /// Counts opening `url` from the address bar or ⌘T as typed.
    mutating func recordTyped(_ url: URL) {
        guard Self.isRecorded(url) else { return }
        typedSites[Self.site(of: url), default: 0] += 1
    }

    private mutating func rebuildIndex() {
        meta.removeAll(keepingCapacity: true)
        meta.reserveCapacity(entries.count)
        knownKeys.removeAll(keepingCapacity: true)
        knownKeys.reserveCapacity(entries.count)
        for entry in entries {
            meta.append(EntryMeta(entry))
            knownKeys.insert(VisitKey(url: entry.url, profileID: entry.profileID))
        }
    }

    /// Oldest entries are dropped past this.
    static let limit = 20_000

    /// Only web pages are kept; internal and extension pages aren't.
    static func isRecorded(_ url: URL) -> Bool {
        url.scheme == "http" || url.scheme == "https"
    }

    mutating func recordVisit(to url: URL, title: String?, profileID: Profile.ID, at date: Date = .now) {
        guard Self.isRecorded(url) else { return }
        let title = title?.isEmpty == false ? title! : (url.host() ?? url.absoluteString)
        let key = VisitKey(url: url, profileID: profileID)
        if knownKeys.insert(key).inserted {
            let entry = HistoryEntry(url: url, title: title, profileID: profileID, lastVisited: date)
            entries.insert(entry, at: 0)
            meta.insert(EntryMeta(entry), at: 0)
            if entries.count > Self.limit {
                for dropped in entries[Self.limit...] {
                    knownKeys.remove(VisitKey(url: dropped.url, profileID: dropped.profileID))
                }
                entries.removeLast(entries.count - Self.limit)
                meta.removeLast(meta.count - Self.limit)
            }
        } else if let i = entries.firstIndex(where: { $0.url == url && $0.profileID == profileID }) {
            var entry = entries.remove(at: i)
            var entryMeta = meta.remove(at: i)
            if entry.title != title {
                entry.title = title
                let lower = title.lowercased()
                entryMeta.titleLower = lower
                entryMeta.titleIsASCII = lower.utf8.allSatisfy { $0 < 128 }
            }
            entry.lastVisited = date
            entry.visitCount += 1
            entries.insert(entry, at: 0)
            meta.insert(entryMeta, at: 0)
        }
    }

    /// A page's title arrives after its address; this fills it in without counting a visit.
    /// Returns false when the entry already had that title.
    @discardableResult
    mutating func updateTitle(_ title: String, for url: URL, profileID: Profile.ID) -> Bool {
        guard !title.isEmpty, knownKeys.contains(VisitKey(url: url, profileID: profileID)),
              let i = entries.firstIndex(where: { $0.url == url && $0.profileID == profileID }),
              entries[i].title != title else { return false }
        entries[i].title = title
        let lower = title.lowercased()
        meta[i].titleLower = lower
        meta[i].titleIsASCII = lower.utf8.allSatisfy { $0 < 128 }
        return true
    }

    mutating func remove(_ ids: Set<HistoryEntry.ID>) {
        guard !ids.isEmpty else { return }
        filterKeeping { !ids.contains($0.id) }
    }

    /// Deletes visits since `date` (everything when nil), in one profile or all of them.
    mutating func clear(since date: Date? = nil, profileID: Profile.ID? = nil) {
        if date == nil && profileID == nil {
            entries.removeAll()
            meta.removeAll()
            knownKeys.removeAll()
            typedSites.removeAll()
            return
        }
        filterKeeping { entry in
            !((date.map { entry.lastVisited >= $0 } ?? true) && (profileID.map { entry.profileID == $0 } ?? true))
        }
    }

    mutating func removeProfile(_ profileID: Profile.ID) {
        filterKeeping { $0.profileID != profileID }
    }

    private mutating func filterKeeping(_ keep: (HistoryEntry) -> Bool) {
        var newEntries: [HistoryEntry] = []
        var newMeta: [EntryMeta] = []
        newEntries.reserveCapacity(entries.count)
        newMeta.reserveCapacity(meta.count)
        for i in entries.indices {
            let entry = entries[i]
            if keep(entry) {
                newEntries.append(entry)
                newMeta.append(meta[i])
            } else {
                knownKeys.remove(VisitKey(url: entry.url, profileID: entry.profileID))
            }
        }
        entries = newEntries
        meta = newMeta
    }

    /// Fast byte-level substring check for ASCII strings; falls back to Swift Unicode matching otherwise.
    private static func fastContains(_ haystack: String, isASCII: Bool, needle: String, needleIsASCII: Bool) -> Bool {
        guard isASCII && needleIsASCII else { return haystack.contains(needle) }
        var haystack = haystack
        var needle = needle
        let matched: Bool? = haystack.withUTF8 { hBuf in
            needle.withUTF8 { nBuf in
                guard !nBuf.isEmpty else { return true }
                guard hBuf.count >= nBuf.count, let hBase = hBuf.baseAddress, let nBase = nBuf.baseAddress else { return false }
                return memmem(hBase, hBuf.count, nBase, nBuf.count) != nil
            }
        }
        return matched ?? haystack.contains(needle)
    }

    /// Entries whose title or address contain every word of `query`, best first: title and
    /// host matches, then how often and how recently the page was visited.
    func search(_ query: String, profileID: Profile.ID? = nil, limit: Int = 50, now: Date = .now) -> [HistoryEntry] {
        guard limit > 0 else { return [] }
        let words = query.lowercased().split(separator: " ").map(String.init)
        if words.isEmpty {
            if let profileID {
                var out: [HistoryEntry] = []
                out.reserveCapacity(min(limit, entries.count))
                for entry in entries where entry.profileID == profileID {
                    out.append(entry)
                    if out.count >= limit { break }
                }
                return out
            }
            return Array(entries.prefix(limit))
        }
        let indices = matchIndices(words: words, profileID: profileID, among: nil)
        return rankIndices(indices, words: words, limit: limit, now: now)
    }

    /// Indices into `entries` matching every word of `query`, newest first. Used by
    /// `HistoryStore` so incremental keystroke narrowing reuses precomputed lowercase strings.
    func matchIndices(_ query: String, profileID: Profile.ID? = nil, among candidateIndices: [Int]? = nil) -> [Int] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        return matchIndices(words: words, profileID: profileID, among: candidateIndices)
    }

    private func matchIndices(words: [String], profileID: Profile.ID?, among candidateIndices: [Int]?) -> [Int] {
        let wordASCII = words.map { $0.utf8.allSatisfy { $0 < 128 } }
        var out: [Int] = []
        let checkIndex: (Int) -> Void = { i in
            if let profileID, entries[i].profileID != profileID { return }
            if words.isEmpty { out.append(i); return }
            let m = meta[i]
            for w in words.indices {
                let word = words[w], isASCII = wordASCII[w]
                if !Self.fastContains(m.titleLower, isASCII: m.titleIsASCII, needle: word, needleIsASCII: isASCII) &&
                    !Self.fastContains(m.urlLower, isASCII: m.urlIsASCII, needle: word, needleIsASCII: isASCII) {
                    return
                }
            }
            out.append(i)
        }
        if let candidateIndices {
            out.reserveCapacity(candidateIndices.count)
            for i in candidateIndices where i < entries.count { checkIndex(i) }
        } else {
            for i in entries.indices { checkIndex(i) }
        }
        return out
    }

    /// Ranks matched indices using precomputed lowercase host & title, keeping the top `limit`.
    func rankIndices(_ indices: [Int], for query: String, limit: Int, now: Date = .now) -> [HistoryEntry] {
        guard limit > 0 else { return [] }
        let words = query.lowercased().split(separator: " ").map(String.init)
        if words.isEmpty {
            return indices.prefix(limit).map { entries[$0] }
        }
        return rankIndices(indices, words: words, limit: limit, now: now)
    }

    private func rankIndices(_ indices: [Int], words: [String], limit: Int, now: Date) -> [HistoryEntry] {
        guard !indices.isEmpty, limit > 0 else { return [] }
        let dotWords = words.map { "." + $0 }
        let spaceWords = words.map { " " + $0 }
        let wordASCII = words.map { $0.utf8.allSatisfy { $0 < 128 } }
        let nowTime = now.timeIntervalSinceReferenceDate

        var top: [(index: Int, score: Double)] = []
        top.reserveCapacity(min(indices.count, limit) + 1)

        for i in indices {
            let entry = entries[i]
            let m = meta[i]
            var score = 0.0
            for w in words.indices {
                let word = words[w], isASCII = wordASCII[w]
                if m.hostLower.hasPrefix(word) || Self.fastContains(m.hostLower, isASCII: m.urlIsASCII, needle: dotWords[w], needleIsASCII: isASCII) {
                    score += 4
                }
                if m.titleLower.hasPrefix(word) || Self.fastContains(m.titleLower, isASCII: m.titleIsASCII, needle: spaceWords[w], needleIsASCII: isASCII) {
                    score += 2
                }
            }
            score += log2(Double(entry.visitCount) + 1)
            let days = (nowTime - entry.lastVisited.timeIntervalSinceReferenceDate) / 86_400
            score += max(0, 3 - days / 7)

            if top.count < limit {
                Self.insertDescending(&top, item: (i, score))
            } else if score > top[top.count - 1].score {
                top.removeLast()
                Self.insertDescending(&top, item: (i, score))
            }
        }
        return top.map { entries[$0.index] }
    }

    /// Inserts `(index, score)` into a small descending-sorted top-K buffer (ties keep earlier items).
    private static func insertDescending(_ buffer: inout [(index: Int, score: Double)], item: (index: Int, score: Double)) {
        var lo = 0, hi = buffer.count
        while lo < hi {
            let mid = (lo + hi) >> 1
            if buffer[mid].score >= item.score { lo = mid + 1 } else { hi = mid }
        }
        buffer.insert(item, at: lo)
    }

    /// Every entry whose title or address contains every word of `query`, newest first.
    /// `candidates` narrows the search to an earlier result, since whatever matches "githu"
    /// also matched "gith": typing then only looks through what's left.
    func matches(_ query: String, profileID: Profile.ID? = nil, among candidates: [HistoryEntry]? = nil) -> [HistoryEntry] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        if candidates == nil {
            return matchIndices(words: words, profileID: profileID, among: nil).map { entries[$0] }
        }
        return candidates!.filter { entry in
            guard profileID.map({ entry.profileID == $0 }) ?? true else { return false }
            guard !words.isEmpty else { return true }
            let titleLower = entry.title.lowercased()
            let urlLower = entry.url.absoluteString.lowercased()
            return words.allSatisfy { titleLower.contains($0) || urlLower.contains($0) }
        }
    }

    /// Orders `matches` for `query`, best first, and keeps the first `limit`.
    static func rank(_ matches: [HistoryEntry], for query: String, limit: Int, now: Date = .now) -> [HistoryEntry] {
        guard limit > 0 else { return [] }
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return Array(matches.prefix(limit)) }
        let dotWords = words.map { "." + $0 }
        let spaceWords = words.map { " " + $0 }
        let nowTime = now.timeIntervalSinceReferenceDate

        var top: [(index: Int, score: Double)] = []
        top.reserveCapacity(min(matches.count, limit) + 1)

        for i in matches.indices {
            let entry = matches[i]
            let host = (entry.url.host() ?? "").lowercased()
            let title = entry.title.lowercased()
            var score = 0.0
            for w in words.indices {
                let word = words[w]
                if host.hasPrefix(word) || host.contains(dotWords[w]) { score += 4 }
                if title.hasPrefix(word) || title.contains(spaceWords[w]) { score += 2 }
            }
            score += log2(Double(entry.visitCount) + 1)
            let days = (nowTime - entry.lastVisited.timeIntervalSinceReferenceDate) / 86_400
            score += max(0, 3 - days / 7)

            if top.count < limit {
                insertDescending(&top, item: (i, score))
            } else if score > top[top.count - 1].score {
                top.removeLast()
                insertDescending(&top, item: (i, score))
            }
        }
        return top.map { matches[$0.index] }
    }

    /// History's part of the address bar's suggestions for `query`: the best matching pages,
    /// and, for a one-word query that starts a site's address ("you" → youtube.com), that
    /// site's home page, scored with every visit to the site. That's how Chrome offers a site
    /// you go to often even when you never opened its home page.
    func omniboxMatches(for query: String, now: Date = .now, pageLimit: Int = 12, siteLimit: Int = 3) -> [OmniboxRanking.Match] {
        let parsed = OmniboxRanking.Query(query)
        guard !parsed.words.isEmpty, !entries.isEmpty else { return [] }
        let nowTime = now.timeIntervalSinceReferenceDate
        var top: [(index: Int, score: Double)] = []
        top.reserveCapacity(pageLimit + 1)
        var topMatch: [Int: Double] = [:]

        struct SiteTotal { var visits = 0; var last = 0.0; var root: Int?; var busiest: Int; var match: Double }
        var sites: [String: SiteTotal] = [:]
        let sitesOn = parsed.siteQuery != nil && siteLimit > 0

        for i in entries.indices {
            let m = meta[i]
            let match = OmniboxRanking.matchClass(parsed, address: m.addressLower, host: m.hostLower,
                                                  title: m.titleLower, url: m.urlLower)
            guard match > 0 else { continue }
            let entry = entries[i]
            let last = entry.lastVisited.timeIntervalSinceReferenceDate
            let score = match + OmniboxRanking.frecencyWeight
                * OmniboxRanking.frecency(visits: entry.visitCount, typed: 0, daysAgo: (nowTime - last) / 86_400)
            if top.count < pageLimit {
                Self.insertDescending(&top, item: (i, score))
                topMatch[i] = match
            } else if score > top[top.count - 1].score {
                topMatch[top.removeLast().index] = nil
                Self.insertDescending(&top, item: (i, score))
                topMatch[i] = match
            }
            if sitesOn, let siteQuery = parsed.siteQuery {
                let siteMatch: Double = m.site.hasPrefix(siteQuery) ? OmniboxRanking.addressPrefix
                    : OmniboxText.contains(m.site, "." + siteQuery) ? OmniboxRanking.hostLabel : 0
                guard siteMatch > 0 else { continue }
                let isRoot = entry.url.query() == nil && (entry.url.path() == "/" || entry.url.path().isEmpty)
                if var total = sites[m.site] {
                    total.visits += entry.visitCount
                    total.last = max(total.last, last)
                    if isRoot, total.root.map({ entries[$0].visitCount < entry.visitCount }) ?? true { total.root = i }
                    if entries[total.busiest].visitCount < entry.visitCount { total.busiest = i }
                    sites[m.site] = total
                } else {
                    sites[m.site] = SiteTotal(visits: entry.visitCount, last: last, root: isRoot ? i : nil, busiest: i, match: siteMatch)
                }
            }
        }

        var out = top.map { item in
            OmniboxRanking.Match(entry: entries[item.index], match: topMatch[item.index] ?? 0, score: item.score,
                                 visits: entries[item.index].visitCount, typed: 0, isSiteHome: false)
        }
        guard sitesOn else { return out }
        var siteMatches: [OmniboxRanking.Match] = []
        for (site, total) in sites {
            let typed = typedSites[site] ?? 0
            let score = total.match + OmniboxRanking.frecencyWeight
                * OmniboxRanking.frecency(visits: total.visits, typed: typed, daysAgo: (nowTime - total.last) / 86_400)
            let home: HistoryEntry
            if let root = total.root {
                home = entries[root]
            } else {
                // Never opened the home page itself: offer it on the busiest page's host, once
                // the site has seen more than one visit.
                guard total.visits >= 2 || typed >= 1 else { continue }
                let busiest = entries[total.busiest]
                var parts = URLComponents()
                parts.scheme = busiest.url.scheme
                parts.host = busiest.url.host()
                parts.port = busiest.url.port
                parts.path = "/"
                guard let url = parts.url else { continue }
                home = HistoryEntry(url: url, title: site, profileID: busiest.profileID,
                                    lastVisited: Date(timeIntervalSinceReferenceDate: total.last), visitCount: total.visits)
            }
            siteMatches.append(OmniboxRanking.Match(entry: home, match: total.match, score: score,
                                                    visits: total.visits, typed: typed, isSiteHome: true))
        }
        siteMatches.sort { $0.score > $1.score }
        out.append(contentsOf: siteMatches.prefix(siteLimit))
        return out
    }

    /// The site a page belongs to, for telling sites apart: its host without "www.".
    static func site(of url: URL) -> String {
        let host = (url.host() ?? url.absoluteString).lowercased()
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// One entry per page: when several profiles visited the same address, the first one
    /// (the best match or the newest, as ordered) stands for them all.
    static func uniquePages(_ entries: [HistoryEntry]) -> [HistoryEntry] {
        var seen = Set<URL>()
        return entries.filter { seen.insert($0.url).inserted }
    }

    /// The new tab page's "Jump back in": the latest page of each site visited in a profile
    /// (in any profile, when none is given), newest first, leaving out sites it already
    /// shows (favorites, open tabs).
    func recentSites(profileID: Profile.ID?, excluding sites: Set<String> = [], limit: Int = 6) -> [HistoryEntry] {
        var seen = sites
        var out: [HistoryEntry] = []
        out.reserveCapacity(limit)
        // Entries are newest first, so this stops as soon as it has enough.
        for i in entries.indices where out.count < limit {
            let entry = entries[i]
            if let profileID, entry.profileID != profileID { continue }
            if seen.insert(meta[i].site).inserted { out.append(entry) }
        }
        return out
    }

    /// The new tab page's most visited sites, when a space has no favorites: each site's
    /// visits, counting recent ones more, best first. Shows the site's most visited page.
    func topSites(profileID: Profile.ID, excluding sites: Set<String> = [], limit: Int = 8, now: Date = .now) -> [HistoryEntry] {
        var scores: [String: (entry: HistoryEntry, score: Double)] = [:]
        let nowTime = now.timeIntervalSinceReferenceDate
        for i in entries.indices {
            let entry = entries[i]
            guard entry.profileID == profileID else { continue }
            let site = meta[i].site
            guard !sites.contains(site) else { continue }
            let days = max(0, (nowTime - entry.lastVisited.timeIntervalSinceReferenceDate) / 86_400)
            let score = Double(entry.visitCount) / (1 + days / 14)
            if let best = scores[site] {
                let keepsBest = best.entry.visitCount >= entry.visitCount
                scores[site] = (keepsBest ? best.entry : entry, best.score + score)
            } else {
                scores[site] = (entry, score)
            }
        }
        return scores.values.sorted { $0.score > $1.score }.prefix(limit).map(\.entry)
    }

    /// Entries grouped by the day they were last visited, newest day first.
    static func byDay(_ entries: [HistoryEntry], calendar: Calendar = .current) -> [(day: Date, entries: [HistoryEntry])] {
        guard !entries.isEmpty else { return [] }
        // Entries usually arrive already sorted newest-first; skip the O(N log N) sort when so.
        var isSorted = true
        for i in 1..<entries.count {
            if entries[i - 1].lastVisited < entries[i].lastVisited { isSorted = false; break }
        }
        let ordered = isSorted ? entries : entries.sorted(by: { $0.lastVisited > $1.lastVisited })
        var groups: [(day: Date, entries: [HistoryEntry])] = []
        var currentDayStart = Date.distantFuture
        var currentDayEnd = Date.distantPast
        for entry in ordered {
            let t = entry.lastVisited
            if t >= currentDayStart && t < currentDayEnd {
                groups[groups.count - 1].entries.append(entry)
            } else if let interval = calendar.dateInterval(of: .day, for: t) {
                currentDayStart = interval.start
                currentDayEnd = interval.end
                groups.append((interval.start, [entry]))
            } else {
                let day = calendar.startOfDay(for: t)
                currentDayStart = day
                currentDayEnd = day
                if groups.last?.day == day {
                    groups[groups.count - 1].entries.append(entry)
                } else {
                    groups.append((day, [entry]))
                }
            }
        }
        return groups
    }
}
