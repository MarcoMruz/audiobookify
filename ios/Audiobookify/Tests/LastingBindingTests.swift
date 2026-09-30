import SwiftUI
import XCTest
@testable import Audiobookify

/// The confirm sheet draws once more after its book is queued and the draft is gone.
final class LastingBindingTests: XCTestCase {
    private final class Box { var value: Int? = 1 }

    private func binding(_ box: Box) -> Binding<Int?> {
        Binding(get: { box.value }, set: { box.value = $0 })
    }

    func testItReadsAndWritesTheValueWhileThereIsOne() {
        let box = Box()
        let lasting = Binding(lasting: binding(box), last: 0)
        XCTAssertEqual(lasting.wrappedValue, 1)
        lasting.wrappedValue = 2
        XCTAssertEqual(box.value, 2)
    }

    func testOnceTheValueIsGoneItReadsTheLastOneInsteadOfCrashing() {
        let box = Box()
        let lasting = Binding(lasting: binding(box), last: 7)
        box.value = nil
        XCTAssertEqual(lasting.wrappedValue, 7)
    }

    func testAWriteAfterTheValueIsGoneDoesNotBringItBack() {
        let box = Box()
        let lasting = Binding(lasting: binding(box), last: 7)
        box.value = nil
        lasting.wrappedValue = 3
        XCTAssertNil(box.value)
    }
}
