# Split-flap board for Apple TV

A 24 × 8 split-flap display for tvOS. All 192 flaps can move at once, and the whole board is drawn in one Metal draw call.

![Boards flipping between a greeting, departures and a color pattern](docs/preview.gif)

*Preview rendered on a Mac at 25 fps by the same renderer the app uses.*

## How it works

- **One draw call.** Each flap is two still leaves plus one falling leaf, all instanced. There are no per-flap views or animations.
- **Glyph atlas.** Each character is drawn once with Core Text, at the exact pixel size it appears, into one texture. Emoji are added the first time a board uses them.
- **Timestamps, not frame counts.** `FlipEngine` works out where every flap should be at the time a frame will be shown, so a late frame doesn't slow the cascade.
- **No snapping.** A new board that arrives mid-cascade changes each flap's target. The current flip finishes first.
- **Idle when still.** The display link pauses once every flap has landed.
- **SwiftUI around the edges.** SwiftUI handles the screen, the remote and the stats overlay.

## Run it

Open `SplitFlapTV.xcodeproj` in Xcode and run it on an Apple TV or the tvOS simulator (tvOS 17+). Built with Xcode 27.1.

| Remote | Action |
| --- | --- |
| Left / right | Previous or next board. The last two change all 192 flaps. |
| Play/Pause | Show frame count, dropped frames and longest gap for the last cascade |

## Tests

```bash
cd Core && swift test
```

The tests cover the flip logic and check rendered pixels. To write sample frames and timings on a Mac:

```bash
cd Core && swift run -c release snapshot <existing output folder>
```

## Not done yet

- Frame rate hasn't been measured on Apple TV hardware. Mac timings don't predict it.
- No sound, app icon or Top Shelf image.
