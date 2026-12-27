import AppKit
import SwiftUI

extension NSBezierPath {
    /// A rectangle with the system's continuous corners, like SwiftUI's
    /// `.rect(cornerRadius:)` (`NSBezierPath(roundedRect:)` draws circular arcs).
    convenience init(continuousRect rect: CGRect, radius: CGFloat) {
        self.init(cgPath: Path(roundedRect: rect, cornerRadius: radius, style: .continuous).cgPath)
    }
}
