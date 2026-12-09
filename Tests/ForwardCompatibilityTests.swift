import Foundation
import Testing

/// A space saved (or synced) by a newer Kite still loads here: a value this version doesn't know
/// in any of its stored choices falls back instead of the whole space failing to decode.
struct ForwardCompatibilityTests {
    /// Every stored choice of a space, as a JSON path.
    private static let choices: [[String]] = [["tint"], ["wallpaper"], ["startPage"], ["theme", "appearance"]]

    @Test(arguments: choices)
    func aSpaceWithAnUnknownChoiceStillLoads(_ path: [String]) throws {
        var space = Space(name: "Work", profileID: UUID())
        space.tint = .blue
        space.theme = SpaceTheme(tint: .blue)
        space.wallpaper = .waves
        space.startPage = .orbit
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(space)) as? [String: Any])
        if path.count == 1 {
            json[path[0]] = "from-a-newer-kite"
        } else {
            var inner = try #require(json[path[0]] as? [String: Any])
            inner[path[1]] = "from-a-newer-kite"
            json[path[0]] = inner
        }
        let decoded = try JSONDecoder().decode(Space.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.name == "Work")
    }
}
