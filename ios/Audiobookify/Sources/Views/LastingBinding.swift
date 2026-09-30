import SwiftUI

extension Binding {
    /// A binding to an optional that keeps showing its last value once it is gone.
    /// A sheet draws once more on its way out; `Binding($optional)` traps there.
    init(lasting optional: Binding<Value?>, last: Value) {
        self.init(get: { optional.wrappedValue ?? last },
                  set: { if optional.wrappedValue != nil { optional.wrappedValue = $0 } })
    }
}
