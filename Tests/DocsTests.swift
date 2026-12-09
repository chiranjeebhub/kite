import Foundation
import Testing

/// What the README tells people has to be what the app does.
struct DocsTests {
    private static let readme = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().appending(path: "README.md")

    /// The README's shortcut table: every shortcut it lists is the default of some command.
    @Test func readmeShortcutsAreTheDefaults() throws {
        let text = try String(contentsOf: Self.readme, encoding: .utf8)
        let rows = text.components(separatedBy: "\n")
            .drop { !$0.hasPrefix("| Action | Shortcut |") }.dropFirst(2)
            .prefix { $0.hasPrefix("|") }
        let listed = rows.flatMap { row -> [String] in
            let cells = row.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            return cells.count >= 2 ? cells[1].components(separatedBy: " / ") : []
        }
        #expect(listed.count > 20, "the shortcut table wasn't found in README.md")
        let defaults = Set(ShortcutCommand.allCases.map { $0.defaultShortcut.keyCaps.joined() })
        for shortcut in listed {
            #expect(defaults.contains(shortcut), "README.md lists \(shortcut), which no command has by default")
        }
    }
}
