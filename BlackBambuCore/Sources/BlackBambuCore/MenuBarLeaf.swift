import Foundation

/// What the leaf in the menu bar shows.
public enum MenuBarLeaf: Equatable, Sendable {
    case rest
    /// From 0 to 99. At 0, the outline alone.
    case printing(percent: Int)
    case done

    /// - Parameter isPrint: the print page is still the right one. Otherwise the home screen took its place, and the leaf rests too.
    public init(phase: PrintPhase, percent: Int?, isPrint: Bool) {
        switch phase {
        case .preparing where isPrint: self = .printing(percent: 0)
        case .printing where isPrint, .paused where isPrint: self = percent ?? 0 >= 100 ? .done : .printing(percent: max(0, percent ?? 0))
        case .finished where isPrint: self = .done
        default: self = .rest
        }
    }

    /// The fill goes up from the stem to the tip. We keep the points where x + y does not go past this edge, on the grid of 18, y up.
    /// Nil: nothing to fill.
    public var fillEdge: Double? {
        guard case .printing(let percent) = self, percent > 0 else { return nil }
        return 8.5 + 21.4 * Double(percent) / 100
    }
}
