import SplitFlapCore
import SwiftUI

/// SwiftUI owns the screen and the remote. The board itself is one Metal view.
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var player = BoardPlayer()

    var body: some View {
        BoardView(player: player)
            .ignoresSafeArea()
            .overlay(alignment: .bottomTrailing) {
                if player.showsStats { StatsView(stats: player.stats) }
            }
            .focusable()
            .onMoveCommand { direction in
                switch direction {
                case .left: player.step(by: -1)
                case .right: player.step(by: 1)
                default: break
                }
            }
            .onPlayPauseCommand { player.showsStats.toggle() }
            .accessibilityLabel("Split-flap board")
            .onChange(of: scenePhase, initial: true) { _, phase in
                // An unattended display must not fall asleep while it is showing a board.
                UIApplication.shared.isIdleTimerDisabled = phase == .active
            }
            .task { await player.cycle() }
    }
}

private struct StatsView: View {
    let stats: FrameStats

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Last cascade").foregroundStyle(.secondary)
            Text("\(stats.frames) frames, \(stats.dropped) dropped")
            Text("Longest gap \(stats.longestGap * 1000, format: .number.precision(.fractionLength(1))) ms")
        }
        .font(.system(size: 26, weight: .medium).monospacedDigit())
        .padding(28)
        .background(.black, in: .rect(cornerRadius: 18))
        .padding(60)
    }
}
