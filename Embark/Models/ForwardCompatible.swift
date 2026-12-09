import Foundation

/// A choice stored in saved state or iCloud sync. A value this version doesn't know (saved by a
/// newer Kite) loads as `fallback` instead of making the whole space fail to load.
/// Every stored String enum adopts this; ForwardCompatibilityTests checks the space's choices.
protocol ForwardCompatibleChoice: RawRepresentable, Decodable where RawValue == String {
    static var fallback: Self { get }
}

extension ForwardCompatibleChoice {
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .fallback
    }
}

extension SpaceTint: ForwardCompatibleChoice {
    static var fallback: SpaceTint { .graphite }
}

extension Wallpaper: ForwardCompatibleChoice {
    static var fallback: Wallpaper { .default }
}

extension SpaceTheme.Appearance: ForwardCompatibleChoice {
    static var fallback: SpaceTheme.Appearance { .system }
}

extension StartPage: ForwardCompatibleChoice {
    static var fallback: StartPage { .default }
}
