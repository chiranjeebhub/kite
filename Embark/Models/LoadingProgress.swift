import Foundation

/// How far the page loading bar is drawn. The engine reports progress in a few coarse steps
/// (Chromium sends about 0.1 when a load starts, around 0.3 once the server answers, then
/// nothing until it's done), so the bar keeps creeping between reports instead of stalling,
/// easing toward `ceiling` and never reaching it before the load really finishes.
enum LoadingProgress {
    /// Seconds between creeping steps.
    static let tick = 0.25
    /// The bar slows toward this until the load finishes.
    static let ceiling = 0.9
    /// How quickly it closes the gap to `ceiling`: about two thirds of the way every this many seconds.
    static let pace = 3.0

    /// Where the bar is after `elapsed` seconds more, given where it is drawn and the engine's
    /// latest report. It never goes back, and a report ahead of it moves it straight there.
    static func advance(_ shown: Double, reported: Double, after elapsed: Double = tick) -> Double {
        let start = max(shown, reported)
        guard start < ceiling else { return min(start, 1) }
        return start + (ceiling - start) * (1 - exp(-elapsed / pace))
    }
}
