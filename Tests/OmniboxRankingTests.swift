import Foundation
import Testing

/// How the ⌘T bar and the address field order suggestions (Chrome/Arc style).
struct OmniboxRankingTests {
    private let profile = UUID()
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func url(_ string: String) -> URL { URL(string: string)! }

    private func visit(_ history: inout History, _ address: String, _ title: String, times: Int = 1, daysAgo: Double = 0) {
        for _ in 0..<times {
            history.recordVisit(to: url(address), title: title, profileID: profile,
                                at: now.addingTimeInterval(-daysAgo * 86_400))
        }
    }

    private func rank(_ query: String, history: History, tabs: [BrowserTab] = [], favorites: [Favorite] = [],
                      suggestions: [String] = [], actions: [BrowserAction] = [], allowsInline: Bool = true,
                      typedURL: URL? = nil) -> OmniboxRanking.Outcome {
        OmniboxRanking.rank(query: query, typedURL: typedURL, tabs: tabs, favorites: favorites,
                            history: history.omniboxMatches(for: query, now: now), suggestions: suggestions,
                            suggestionsMatch: true, actions: actions, limits: .init(), allowsInline: allowsInline, now: now)
    }

    @Test func aSiteYouVisitOftenCompletesInlineAboveAFavorite() {
        var history = History()
        visit(&history, "https://www.youtube.com/", "YouTube", times: 12)
        visit(&history, "https://www.youtube.com/watch?v=1", "A video", times: 2)
        visit(&history, "https://yourbank.example/login", "Your Bank", times: 1)
        let favorite = Favorite(title: "You Need a Budget", url: url("https://ynab.com"))
        let outcome = rank("you", history: history, favorites: [favorite])
        #expect(outcome.completion == "youtube.com")
        #expect(outcome.results.first?.pageURL == url("https://www.youtube.com/"))
    }

    @Test func aSiteIsOfferedEvenIfItsHomePageWasNeverOpened() {
        var history = History()
        visit(&history, "https://github.com/apple/swift", "apple/swift", times: 2)
        visit(&history, "https://github.com/apple/swift-format", "swift-format", times: 2)
        let outcome = rank("git", history: history)
        #expect(outcome.completion == "github.com")
        #expect(outcome.results.first?.pageURL == url("https://github.com/"))
    }

    @Test func aPageVisitedOnceIsSuggestedButNotCompleted() {
        var history = History()
        visit(&history, "https://rarely.example/page", "Rarely", times: 1)
        let outcome = rank("rar", history: history)
        #expect(outcome.completion == nil)
        #expect(outcome.results.first == .search("rar"))
        #expect(outcome.results.dropFirst().first?.pageURL == url("https://rarely.example/page"))
    }

    @Test func aTypedSiteCompletesAfterOneVisit() {
        var history = History()
        visit(&history, "https://news.ycombinator.com/", "Hacker News", times: 1)
        history.recordTyped(url("https://news.ycombinator.com/"))
        #expect(rank("news", history: history).completion == "news.ycombinator.com")
    }

    @Test func oneLetterNeedsASiteYouUseALot() {
        var history = History()
        visit(&history, "https://maps.example/", "Maps", times: 2)
        #expect(rank("m", history: history).completion == nil)
        visit(&history, "https://maps.example/", "Maps", times: 4)
        #expect(rank("m", history: history).completion == "maps.example")
    }

    @Test func deletingTurnsCompletionOff() {
        var history = History()
        visit(&history, "https://www.youtube.com/", "YouTube", times: 12)
        let outcome = rank("you", history: history, allowsInline: false)
        #expect(outcome.completion == nil)
        #expect(outcome.results.first == .search("you"))
        #expect(outcome.results.contains { $0.pageURL == url("https://www.youtube.com/") })
    }

    @Test func anAddressNotInHistoryOpensAsTyped() {
        let typed = url("https://example.org")
        let outcome = rank("example.org", history: History(), typedURL: typed)
        #expect(outcome.results.first == .go(typed))
        #expect(outcome.results.contains(.search("example.org")))
    }

    @Test func shortTextInsideAWordDoesNotMatch() {
        var history = History()
        visit(&history, "https://www.youtube.com/", "YouTube", times: 12)
        let outcome = rank("ub", history: history)
        #expect(!outcome.results.contains { $0.pageURL != nil })
    }

    @Test func frecencyOrdersPagesThatMatchAlike() {
        var history = History()
        visit(&history, "https://docs.old.example/", "Docs old", times: 3, daysAgo: 200)
        visit(&history, "https://docs.new.example/", "Docs new", times: 3, daysAgo: 1)
        let pages = rank("docs", history: history, allowsInline: false).results.compactMap(\.pageURL)
        #expect(pages.first == url("https://docs.new.example/"))
    }

    @Test func anOpenTabStandsInForTheSamePageInHistory() {
        var history = History()
        visit(&history, "https://www.youtube.com/", "YouTube", times: 12)
        let tab = BrowserTab(title: "YouTube", url: url("https://www.youtube.com/"))
        let outcome = rank("you", history: history, tabs: [tab])
        #expect(outcome.results.first == .tab(tab))
        #expect(outcome.completion == "youtube.com")
        #expect(outcome.results.filter { $0.pageURL == tab.url }.count == 1)
    }

    @Test func oneSiteDoesNotFillTheList() {
        var history = History()
        for i in 0..<6 { visit(&history, "https://shop.example/item\(i)", "Shop item \(i)", times: 3) }
        visit(&history, "https://shopify.example/", "Shopify", times: 1)
        let pages = rank("shop", history: history).results.compactMap(\.pageURL)
        let shopPages = pages.filter { $0.host() == "shop.example" && $0.path() != "/" }
        #expect(shopPages.count <= 2)
        #expect(pages.contains(url("https://shopify.example/")))
    }

    @Test func actionsComeAfterPagesUnlessPlainlyTyped() {
        let loose = rank("ne", history: History(), actions: [.newWindow]).results
        #expect(loose.first == .search("ne"))
        #expect(loose.last == .action(.newWindow))
        let plain = rank("new w", history: History(), suggestions: ["new world"], actions: [.newWindow]).results
        let actionIndex = plain.firstIndex(of: .action(.newWindow))
        let suggestionIndex = plain.firstIndex(of: .suggestion("new world"))
        #expect(actionIndex != nil && suggestionIndex != nil && actionIndex! < suggestionIndex!)
    }

    @Test func completionKeepsWhatWasTyped() {
        let site = url("https://www.youtube.com/")
        #expect(OmniboxRanking.completion(of: "You", with: site) == "Youtube.com")
        #expect(OmniboxRanking.completion(of: "www.you", with: site) == "www.youtube.com")
        #expect(OmniboxRanking.completion(of: "https://www.you", with: site) == "https://www.youtube.com")
        #expect(OmniboxRanking.completion(of: "youtube.com", with: site) == nil)
        #expect(OmniboxRanking.completion(of: "vimeo", with: site) == nil)
    }

    @Test func typedSitesAreSavedAndCleared() throws {
        var history = History()
        visit(&history, "https://a.example/", "A")
        history.recordTyped(url("https://www.a.example/x"))
        let decoded = try JSONDecoder().decode(History.self, from: JSONEncoder().encode(history))
        #expect(decoded.typedSites["a.example"] == 1)
        history.clear()
        #expect(history.typedSites.isEmpty)
    }
}
