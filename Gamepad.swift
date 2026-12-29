import GameController
import UIKit

struct PadState {
    var stick = CGVector.zero
    var a = false
    /// Левая и правая руки; есть только при паре Joy-Con (или обычном геймпаде).
    var hands: [(stick: CGVector, depth: Bool, grab: Bool)] = []
    var pressed: Set<String> = [] // нажатые именно в этом кадре
}

/// Опрашивает Joy-Con (один или пару) и другие игровые контроллеры.
final class Gamepad {
    private var timer: Timer?
    private var held: Set<String> = []

    func start(_ tick: @escaping (PadState?) -> Void) {
        stop()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard let pad = GCController.controllers().first?.physicalInputProfile else { tick(nil); return }
            var state = PadState()
            // Берём самый отклонённый стик: у одиночного и парных Joy-Con они называются по-разному.
            for d in pad.dpads.values {
                let v = CGVector(dx: CGFloat(d.xAxis.value), dy: CGFloat(d.yAxis.value))
                if hypot(v.dx, v.dy) > max(hypot(state.stick.dx, state.stick.dy), 0.15) { state.stick = v }
            }
            let down = Set([GCInputButtonA, GCInputButtonB, GCInputButtonX, GCInputButtonY]
                .filter { pad.buttons[$0]?.isPressed == true })
            state.a = down.contains(GCInputButtonA)
            if let l = pad.dpads[GCInputLeftThumbstick], let r = pad.dpads[GCInputRightThumbstick] {
                for (stick, shoulder, trigger) in [(l, GCInputLeftShoulder, GCInputLeftTrigger),
                                                   (r, GCInputRightShoulder, GCInputRightTrigger)] {
                    state.hands.append((CGVector(dx: CGFloat(stick.xAxis.value), dy: CGFloat(stick.yAxis.value)),
                                        pad.buttons[shoulder]?.isPressed == true,
                                        pad.buttons[trigger]?.isPressed == true))
                }
            }
            state.pressed = down.subtracting(self.held)
            self.held = down
            tick(state)
        }
    }
    func stop() { timer?.invalidate(); timer = nil; held = [] }
}
