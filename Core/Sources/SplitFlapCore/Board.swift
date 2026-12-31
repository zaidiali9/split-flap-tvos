/// A full board of faces, stored left to right, top to bottom.
public struct Board: Equatable, Sendable {
    public static let columns = 24
    public static let rows = 8
    public static let count = columns * rows

    public var faces: [Face]

    public init() { faces = Array(repeating: .blank, count: Board.count) }

    public subscript(row: Int, column: Int) -> Face {
        get { faces[row * Board.columns + column] }
        set { faces[row * Board.columns + column] = newValue }
    }

    /// Writes text starting at a column. Anything past the right edge is dropped.
    public mutating func write(_ text: String, row: Int, column: Int) {
        for (offset, character) in text.enumerated() where column + offset < Board.columns {
            self[row, column + offset] = Face(character)
        }
    }

    public mutating func writeCentered(_ text: String, row: Int) {
        write(text, row: row, column: max(0, (Board.columns - text.count) / 2))
    }
}

extension Board {
    /// Boards the demo cycles through.
    public static let samples: [Board] = [greeting, departures, palette, stressA, stressB]

    static var greeting: Board {
        var board = Board()
        board.writeCentered("GOOD EVENING", row: 2)
        board.writeCentered("192 FLAPS, ONE DRAW CALL", row: 4)
        let colors = BlockColor.allCases
        for column in 0..<3 {
            board[0, column] = .block(colors[column])
            board[0, Board.columns - 1 - column] = .block(colors[column])
            board[7, column] = .block(colors[column + 3])
            board[7, Board.columns - 1 - column] = .block(colors[column + 3])
        }
        return board
    }

    static var departures: Board {
        var board = Board()
        let lines = [
            "TIME  TO           PLAT",
            "",
            "18:05 NORTH HARBOUR   4",
            "18:12 OLD MILL        1",
            "18:20 AIRPORT ✈️       7",
            "18:31 LAKESIDE        2",
            "18:44 CITY CENTRE     3",
        ]
        for (row, line) in lines.enumerated() { board.write(line, row: row, column: 0) }
        return board
    }

    static var palette: Board {
        var board = Board()
        let colors = BlockColor.allCases
        for row in 0..<Board.rows {
            for column in 0..<Board.columns {
                board[row, column] = .block(colors[(row + column) / 2 % colors.count])
            }
        }
        for (row, text) in [(3, " COLOR AND EMOJI "), (4, "   🚀  🎧  🌙   ")] {
            board.writeCentered(text, row: row)
        }
        return board
    }

    /// The two stress boards differ in every cell, so switching between them moves all 192 flaps.
    static var stressA: Board { stress(offset: 1) }
    static var stressB: Board { stress(offset: 30) }

    private static func stress(offset: Int) -> Board {
        var board = Board()
        let letters = Face.drum.count - 1
        for index in 0..<Board.count {
            board.faces[index] = Face(Face.drum[1 + (index * 5 + offset) % letters])
        }
        return board
    }
}
