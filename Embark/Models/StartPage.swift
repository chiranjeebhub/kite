import Foundation

/// How a space's start page (what it shows with nothing open) is laid out and drawn. Each space
/// picks its own from the page's menu.
enum StartPage: String, Codable, CaseIterable, Identifiable {
    /// A column down the left of the space's sky, where a kite crosses with the day.
    case kite
    /// The time, a line to search on and the favorites' icons. Nothing else.
    case minimal
    /// A dial in the middle with the favorites in orbit around it.
    case orbit
    /// The time as large as the page is wide, over the space's colors.
    case poster
    /// A terminal: a prompt to search from, and everything else as its output.
    case console

    static let `default` = StartPage.kite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .kite: "Kite"
        case .minimal: "Minimal"
        case .orbit: "Orbit"
        case .poster: "Poster"
        case .console: "Console"
        }
    }

    /// A design saved by a later version of Kite shows as the default one here.
    init(from decoder: Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        self = StartPage(rawValue: name) ?? .default
    }
}

extension Space {
    var resolvedStartPage: StartPage { startPage ?? .default }
}
