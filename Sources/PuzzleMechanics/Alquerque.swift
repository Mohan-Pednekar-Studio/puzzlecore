import Foundation

/// The 5×5 alquerque board; point y × 5 + x. Diagonals run only through points
/// where x + y is even.
enum Alquerque {
    static let lines: [[Int]] = {
        func point(_ x: Int, _ y: Int) -> Int { y * 5 + x }
        var result = [[Int]]()
        for i in 0..<5 {
            result.append((0..<5).map { point($0, i) })
            result.append((0..<5).map { point(i, $0) })
        }
        for offset in [-2, 0, 2] {
            var line = [Int]()
            for x in 0..<5 where (0..<5).contains(x - offset) { line.append(point(x, x - offset)) }
            result.append(line)
        }
        for sum in [2, 4, 6] {
            var line = [Int]()
            for x in 0..<5 where (0..<5).contains(sum - x) { line.append(point(x, sum - x)) }
            result.append(line)
        }
        return result
    }()
    static let points: [LeapPoint] = (0..<25).map { (index: Int) -> LeapPoint in
        .init(x: Double(index % 5 - 2) / 2, y: Double(index / 5 - 2) / 2)
    }
    static let segments: [[Int]] = lines.map { [$0[0], $0[$0.count - 1]] }
}
