import Foundation
import PuzzleMechanics

// Controlled local test vectors only; no production stream or browser route.
// Feed exact JSON bytes as lines and preserve the wire's ordinary response.
while let line = readLine() {
    print(String(decoding: ClueLoopFenceWireV1.handle(Data(line.utf8)), as: UTF8.self))
}
