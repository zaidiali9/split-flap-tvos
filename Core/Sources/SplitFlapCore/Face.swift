/// What a single flap can show.
public enum Face: Hashable, Sendable {
    case blank
    case character(Character)
    case block(BlockColor)
    case emoji(Character)

    /// The order of characters on the drum. A flap only ever steps forward through it.
    public static let drum: [Character] = Array(" ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,:;!?'\"-/&@#$%()+=*")

    private static let drumPositions: [Character: Int] = Dictionary(
        uniqueKeysWithValues: drum.enumerated().map { ($1, $0) }
    )

    /// Text is shown in upper case. Anything the drum doesn't carry is treated as an emoji.
    public init(_ character: Character) {
        if character == " " {
            self = .blank
        } else if let upper = character.uppercased().first, Face.drumPositions[upper] != nil {
            self = .character(upper)
        } else {
            self = .emoji(character)
        }
    }

    /// Position on the drum, or nil for color blocks and emoji.
    var drumIndex: Int? {
        switch self {
        case .blank: 0
        case .character(let character): Face.drumPositions[character]
        case .block, .emoji: nil
        }
    }

    init(drumIndex: Int) {
        self = drumIndex == 0 ? .blank : .character(Face.drum[drumIndex])
    }
}

public enum BlockColor: CaseIterable, Sendable {
    case coral, amber, lime, teal, sky, plum
}
