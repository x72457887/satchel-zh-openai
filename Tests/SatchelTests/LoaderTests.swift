import XCTest
@testable import Satchel

final class LoaderTests: XCTestCase {
    // MARK: Working indicator motion

    func testLoopStartsAsATriangleAndRepeats() {
        let start = LoaderMotion.frame(at: 0)
        XCTAssertEqual(start.line, 0, accuracy: 0.0001)
        XCTAssertNil(start.active)
        let again = LoaderMotion.frame(at: LoaderMotion.cycle)
        XCTAssertEqual(again.line, 0, accuracy: 0.0001)
        let a = LoaderMotion.frame(at: 0.7), b = LoaderMotion.frame(at: 0.7 + LoaderMotion.cycle * 3)
        XCTAssertEqual(a.angle, b.angle, accuracy: 0.0001)
        XCTAssertEqual(a.line, b.line, accuracy: 0.0001)
    }

    func testDotsTurnThenBecomeALineThenFoldBack() {
        let spinning = LoaderMotion.frame(at: 0.6)
        XCTAssertEqual(spinning.line, 0, accuracy: 0.0001)
        XCTAssertGreaterThan(spinning.angle, 0)
        let midMorph = LoaderMotion.frame(at: LoaderMotion.spinTime + LoaderMotion.toLineTime / 2)
        XCTAssertGreaterThan(midMorph.line, 0.1)
        XCTAssertLessThan(midMorph.line, 0.9)
        let inLine = LoaderMotion.frame(at: LoaderMotion.spinTime + LoaderMotion.toLineTime + 0.1)
        XCTAssertEqual(inLine.line, 1, accuracy: 0.0001)
        let folding = LoaderMotion.frame(at: LoaderMotion.cycle - LoaderMotion.toTriangleTime / 2)
        XCTAssertGreaterThan(folding.line, 0.1)
        XCTAssertLessThan(folding.line, 0.9)
    }

    func testOneDotIsLitAtATimeAlongTheLine() {
        let begin = LoaderMotion.spinTime + LoaderMotion.toLineTime
        let step = LoaderMotion.lineTime / 3
        let lit = (0..<3).map { LoaderMotion.frame(at: begin + step * Double($0) + 0.01).active }
        XCTAssertEqual(lit, [2, 0, 1])
        XCTAssertNil(LoaderMotion.frame(at: 0.3).active)
    }

    func testPositionsFormATriangleThenALeftToRightLine() {
        let triangle = LoaderMotion.positions(for: LoaderMotion.Frame(line: 0, angle: 0, active: nil))
        XCTAssertEqual(triangle[0].y, -1, accuracy: 0.0001)
        XCTAssertGreaterThan(triangle[1].y, 0)
        XCTAssertGreaterThan(triangle[1].x, 0)
        XCTAssertLessThan(triangle[2].x, 0)
        let line = LoaderMotion.positions(for: LoaderMotion.Frame(line: 1, angle: 0, active: nil))
        for point in line { XCTAssertEqual(point.y, 0, accuracy: 0.0001) }
        XCTAssertEqual(line[2].x, -1, accuracy: 0.0001)
        XCTAssertEqual(line[0].x, 0, accuracy: 0.0001)
        XCTAssertEqual(line[1].x, 1, accuracy: 0.0001)
    }

    func testAFullTurnLandsBackOnTheTriangle() {
        let rest = LoaderMotion.positions(for: LoaderMotion.Frame(line: 0, angle: 0, active: nil))
        let turned = LoaderMotion.positions(for: LoaderMotion.Frame(line: 0, angle: 2 * Double.pi, active: nil))
        for index in 0..<3 {
            XCTAssertEqual(rest[index].x, turned[index].x, accuracy: 0.0001)
            XCTAssertEqual(rest[index].y, turned[index].y, accuracy: 0.0001)
        }
    }

    func testDashGlowStaysInRangeAndMoves() {
        for index in 0..<28 {
            let value = LoaderMotion.dashLevel(index: index, count: 28, time: 0.9)
            XCTAssertGreaterThanOrEqual(value, 0.18)
            XCTAssertLessThanOrEqual(value, 1)
        }
        let first = (0..<28).max { LoaderMotion.dashLevel(index: $0, count: 28, time: 0.2) < LoaderMotion.dashLevel(index: $1, count: 28, time: 0.2) }!
        let later = (0..<28).max { LoaderMotion.dashLevel(index: $0, count: 28, time: 1.2) < LoaderMotion.dashLevel(index: $1, count: 28, time: 1.2) }!
        XCTAssertLessThan(first, later)
    }

    // MARK: Dictation level

    func testLoudnessMapping() {
        let silent: [Float] = Array(repeating: 0, count: 64)
        let loud: [Float] = (0..<64).map { $0 % 2 == 0 ? 0.5 : -0.5 }
        XCTAssertEqual(silent.withUnsafeBufferPointer { DictationMeter.rms($0) }, 0)
        XCTAssertEqual(loud.withUnsafeBufferPointer { DictationMeter.rms($0) }, 0.5, accuracy: 0.0001)
        XCTAssertEqual(DictationMeter.level(fromRMS: 0), 0)
        XCTAssertEqual(DictationMeter.level(fromRMS: 0.0001), 0)
        XCTAssertEqual(DictationMeter.level(fromRMS: 1), 1)
        let quiet = DictationMeter.level(fromRMS: 0.01)
        let louder = DictationMeter.level(fromRMS: 0.1)
        XCTAssertGreaterThan(quiet, 0)
        XCTAssertGreaterThan(louder, quiet)
    }

    func testBarsAreDotsWhenQuietAndGrowWithTheVoice() {
        XCTAssertEqual(DictationMeter.barHeight(level: 0, dot: 3, maxHeight: 26), 3)
        XCTAssertEqual(DictationMeter.barHeight(level: 0.05, dot: 3, maxHeight: 26), 3)
        XCTAssertEqual(DictationMeter.barHeight(level: 1, dot: 3, maxHeight: 26), 26)
        XCTAssertEqual(DictationMeter.barHeight(level: 5, dot: 3, maxHeight: 26), 26)
        XCTAssertLessThan(DictationMeter.barHeight(level: 0.4, dot: 3, maxHeight: 26), DictationMeter.barHeight(level: 0.8, dot: 3, maxHeight: 26))
    }

    func testLevelHistoryKeepsTheNewestAndClamps() {
        var levels: [Double] = []
        for value in stride(from: 0.0, through: 3.0, by: 0.1) { levels = DictationMeter.pushed(levels, value, keep: 10) }
        XCTAssertEqual(levels.count, 10)
        XCTAssertEqual(levels.last, 1)
        XCTAssertEqual(DictationMeter.pushed([], -2, keep: 5), [0])
    }

    func testNoticeOnlyWhenDictationFailsWithWordsHeard() {
        XCTAssertTrue(DictationMeter.shouldWarn(listening: true, heardWords: true))
        XCTAssertFalse(DictationMeter.shouldWarn(listening: true, heardWords: false))
        XCTAssertFalse(DictationMeter.shouldWarn(listening: false, heardWords: true))
        XCTAssertTrue(DictationMeter.notice.hasPrefix("Some dictated words"))
    }

    // MARK: Steps

    func testStepsDropTheTimerAndRepeats() {
        XCTAssertEqual(LoaderSteps.clean("Searching the web · 14s"), "Searching the web")
        var steps = LoaderSteps.record([], label: "Thinking")
        steps = LoaderSteps.record(steps, label: "Thinking · 2s")
        steps = LoaderSteps.record(steps, label: "Searching the web · 4s")
        steps = LoaderSteps.record(steps, label: "Searching the web · 6s")
        steps = LoaderSteps.record(steps, label: "Thinking")
        XCTAssertEqual(steps, ["Thinking", "Searching the web", "Thinking"])
        XCTAssertEqual(LoaderSteps.record(steps, label: "   "), steps)
    }
}
