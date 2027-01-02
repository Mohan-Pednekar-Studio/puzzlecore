import Foundation
import PuzzleMechanics

// Test-only newline-delimited UTF-8 transport. Every JSON response is exactly
// the authoritative wire response; there is no copied puzzle logic.
while let line = readLine() {
    print(String(decoding: PictureJigsawWireV1.handle(Data(line.utf8)), as: UTF8.self))
}
