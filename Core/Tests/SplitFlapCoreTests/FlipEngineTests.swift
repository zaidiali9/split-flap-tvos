import Testing
@testable import SplitFlapCore

struct FlipEngineTests {
    private func faces(_ text: String) -> [Face] { text.map { Face($0) } }

    @Test func everyFlapLandsOnItsTarget() {
        var engine = FlipEngine(count: Board.count, seed: 1)
        for (index, board) in Board.samples.enumerated() {
            let start = Double(index) * 10
            engine.show(board.faces, at: start)
            engine.advance(to: start + 5)
            #expect(!engine.isMoving)
            for flap in 0..<Board.count {
                #expect(engine.pose(of: flap, at: start + 5).current == board.faces[flap])
            }
        }
    }

    @Test func stressBoardsMoveEveryFlap() {
        #expect(zip(Board.stressA.faces, Board.stressB.faces).allSatisfy { $0 != $1 })
    }

    @Test func noFlapTakesMoreThanTheMaximumFlips() {
        for target in Face.drum.dropFirst() {
            for origin in Face.drum where origin != target {
                var engine = FlipEngine(count: 1, seed: 2)
                engine.show([Face(origin)], at: 0, animated: false)
                engine.show([Face(target)], at: 0)
                var seen: [Face] = []
                for tick in 0...400 {
                    let now = Double(tick) * 0.01
                    engine.advance(to: now)
                    let face = engine.pose(of: 0, at: now).current
                    if seen.last != face { seen.append(face) }
                }
                #expect(seen.count - 1 <= FlipEngine.Timing().maxFlips)
                #expect(seen.last == Face(target))
            }
        }
    }

    @Test func aLateFrameDoesNotSlowTheCascade() {
        var smooth = FlipEngine(count: 1, seed: 3)
        var stalled = FlipEngine(count: 1, seed: 3)
        smooth.show(faces("Q"), at: 0)
        stalled.show(faces("Q"), at: 0)
        for tick in 0...36 { smooth.advance(to: Double(tick) / 60) }
        stalled.advance(to: 0.6)
        #expect(smooth.pose(of: 0, at: 0.6) == stalled.pose(of: 0, at: 0.6))
    }

    @Test func changingTargetMidFlipDoesNotSnap() {
        var engine = FlipEngine(count: 1, seed: 4)
        engine.show(faces("Z"), at: 0)
        engine.advance(to: 0.35)
        let before = engine.pose(of: 0, at: 0.35)
        #expect(before.progress > 0)
        engine.show(faces("5"), at: 0.35)
        #expect(engine.pose(of: 0, at: 0.35) == before)
        engine.advance(to: 4)
        #expect(engine.pose(of: 0, at: 4).current == Face("5"))
    }

    @Test func blocksAndEmojiTakeOneFlip() {
        var engine = FlipEngine(count: 2, seed: 5)
        engine.show([.block(.teal), .emoji("🚀")], at: 0)
        engine.advance(to: 0.18 + 0.13)
        #expect(!engine.isMoving)
    }

    @Test func unchangedFlapsStayStill() {
        var engine = FlipEngine(count: 2, seed: 6)
        engine.show(faces("AB"), at: 0, animated: false)
        engine.show(faces("AC"), at: 0)
        engine.advance(to: 0.2)
        #expect(engine.pose(of: 0, at: 0.2) == .init(current: Face("A"), next: Face("A"), progress: 0))
    }

    @Test func textIsUpperCasedAndClipped() {
        var board = Board()
        board.write("hello", row: 0, column: 22)
        #expect(board[0, 22] == .character("H"))
        #expect(board[0, 23] == .character("E"))
        #expect(board[1, 0] == .blank)
    }
}
