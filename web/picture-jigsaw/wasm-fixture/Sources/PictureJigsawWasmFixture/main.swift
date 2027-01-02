import Foundation
import PuzzleMechanics
import JavaScriptKit

// Exact product-style pass-through. No fixture generator or board rules.
@JS func pictureJigsawWireRequest(_ text: String) -> String {
    String(decoding: PictureJigsawWireV1.handle(Data(text.utf8)), as: UTF8.self)
}
