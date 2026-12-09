import Foundation
import Testing

/// The page loading bar keeps moving between the engine's few coarse progress reports.
struct LoadingProgressTests {
    /// Steps the bar the way the view does, holding the engine's report fixed.
    private func creep(from shown: Double, reported: Double, seconds: Double) -> Double {
        var shown = shown
        for _ in 0..<Int(seconds / LoadingProgress.tick) { shown = LoadingProgress.advance(shown, reported: reported) }
        return shown
    }

    @Test func barKeepsMovingWhenTheEngineStallsAtAThird() {
        let afterOne = creep(from: 0.3, reported: 0.3, seconds: 1)
        let afterThree = creep(from: 0.3, reported: 0.3, seconds: 3)
        #expect(afterOne > 0.4)
        #expect(afterThree > afterOne + 0.1)
    }

    @Test func barNeverReachesTheEndBeforeTheLoadFinishes() {
        let afterAMinute = creep(from: 0.1, reported: 0.1, seconds: 60)
        #expect(afterAMinute < LoadingProgress.ceiling)
        #expect(afterAMinute > 0.85)
    }

    @Test func barNeverGoesBackAndJumpsToAReportAheadOfIt() {
        #expect(LoadingProgress.advance(0.6, reported: 0.3) > 0.6)
        #expect(LoadingProgress.advance(0.4, reported: 0.95) == 0.95)
    }
}
