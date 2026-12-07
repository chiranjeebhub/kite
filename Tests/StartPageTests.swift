import Foundation
import Testing


/// A space's start page design: what it is by default, and how saved choices load.
struct StartPageTests {
    @Test func spacesSavedBeforeDesignsGetKite() throws {
        let space = Space(name: "Work", profileID: UUID())
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(space)) as? [String: Any])
        json["startPage"] = nil
        let decoded = try JSONDecoder().decode(Space.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.resolvedStartPage == .kite)
    }

    @Test func aChosenDesignIsKept() throws {
        var space = Space(name: "Work", profileID: UUID())
        space.startPage = .console
        let decoded = try JSONDecoder().decode(Space.self, from: JSONEncoder().encode(space))
        #expect(decoded.resolvedStartPage == .console)
    }

    @Test func aDesignFromALaterVersionShowsAsTheDefault() throws {
        let decoded = try JSONDecoder().decode([StartPage].self, from: Data(#"["hologram", "poster"]"#.utf8))
        #expect(decoded == [.kite, .poster])
    }

    @Test func everyDesignHasItsOwnName() {
        #expect(Set(StartPage.allCases.map(\.title)).count == StartPage.allCases.count)
        #expect(StartPage.default == .kite)
    }
}
