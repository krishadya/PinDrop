import Foundation
import Testing
@testable import PinDrop

struct LocationProgramTests {
    typealias Value = LocationProgram.XPCValue

    @Test func messagesSurviveTheTrip() throws {
        let value = Value.dictionary(["latitude": .double(-33.8568), "name": .string("Opéra"), "on": .bool(true), "count": .int(-2),
                                      "size": .uint(7), "raw": .data(Data([1, 2, 3, 4, 5])), "list": .array([.dictionary([:]), .null])])
        var reader = LocationProgram.Reader(value.encoded)
        #expect(try Value(from: &reader) == value)
    }

    @Test func messagesAreWrittenTheWayTheIPhoneReadsThem() {
        let bytes = LocationProgram.message(0x10101, id: 1, .dictionary(["a": .string("hi")]))
        let expected = """
            920bb029 01010100 2400000000000000 0100000000000000 42371342 05000000 \
            00f00000 14000000 01000000 61000000 00900000 03000000 68690000
            """
        let written = bytes.map { String(format: "%02x", $0) }.joined()
        #expect(written == expected.filter { $0 != " " })
    }

    @Test func anAnswerThatIsCutOffIsRefused() {
        var reader = LocationProgram.Reader(Value.string("Home").encoded.dropLast(4))
        #expect(throws: LocationProgram.Problem.self) { try Value(from: &reader) }
    }

    @Test(arguments: [0, 1, 2999, 3000, 3001, 6000, 10_800, 20_001])
    func longRoutesKeepTheirEnds(_ count: Int) {
        let points = Array(0..<count), sent = LocationProgram.thinned(points)
        #expect(sent.count <= 3000)
        #expect(sent.first == points.first && sent.last == points.last)
        #expect(count > 3000 || sent == points)
        #expect(sent == sent.sorted())
    }
}
