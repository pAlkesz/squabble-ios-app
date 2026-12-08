import SwiftUI

extension Text {
    /// Runs texts together, each keeping its own styling: what `+` did before iOS 26
    /// deprecated it in favour of interpolation.
    static func joined(_ parts: Text...) -> Text {
        parts.dropFirst().reduce(parts.first ?? Text(verbatim: "")) { Text("\($0)\($1)") }
    }
}
