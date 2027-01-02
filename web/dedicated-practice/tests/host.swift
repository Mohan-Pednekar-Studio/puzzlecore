import Foundation
import PuzzleMechanics

let arguments = CommandLine.arguments
guard arguments.count >= 2 else { exit(2) }
let data = FileHandle.standardInput.readDataToEndOfFile()
let result: Data?
switch arguments[1] {
case "describe":
    result = DedicatedPracticeDescriptor.encodedJSON()
case "request", "record":
    guard arguments.count == 3, let family = DedicatedPracticeFamily(rawValue: arguments[2]) else { exit(2) }
    if arguments[1] == "request" {
        result = DedicatedPracticeWireV1.handle(data, expectedFamily: family)
    } else {
        result = DedicatedPracticeRecord.decode(data, expectedFamily: family)?.encodedJSON()
    }
default:
    exit(2)
}
guard let bytes = result else { exit(3) }
FileHandle.standardOutput.write(bytes)
