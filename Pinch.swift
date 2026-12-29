import CoreGraphics
import Foundation

enum PinchEvent: Equatable { case none, began, moved, ended }

/// Гистерезис и задержка защищают от случайных нажатий.
struct PinchDetector {
    private var closedSince: TimeInterval?
    private(set) var active = false

    /// ratio: расстояние между кончиками пальцев / размер ладони
    mutating func update(ratio: CGFloat?, time: TimeInterval, hold: TimeInterval) -> PinchEvent {
        guard let ratio, ratio < (active ? 0.55 : 0.35) else {
            closedSince = nil
            if active { active = false; return .ended }
            return .none
        }
        if active { return .moved }
        if closedSince == nil { closedSince = time }
        if time - closedSince! >= hold { active = true; return .began }
        return .none
    }
}
