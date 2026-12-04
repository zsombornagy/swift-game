import EmberwickCore
import GameController

/// The gamepads, with the same buttons as on a Mac. What they do is up to the player; see `Bindings`.
@MainActor
final class Pads {
    /// A gamepad keeps its place in here, which is its number, for as long as it is there.
    private var places: [GCController?] = []

    func read(into session: Session) {
        let here = GCController.controllers().filter { $0.extendedGamepad != nil }
        for k in places.indices {
            guard let c = places[k], !here.contains(where: { $0 === c }) else { continue }
            places[k] = nil
            session.remove(pad: k)
        }
        for c in here where !places.contains(where: { $0 === c }) {
            if let free = places.firstIndex(where: { $0 == nil }) { places[free] = c } else { places.append(c) }
        }
        for (k, c) in places.enumerated() {
            guard let pad = c?.extendedGamepad else { continue }
            let buttons: [(GCControllerButtonInput?, PadButton)] = [
                (pad.buttonA, .a), (pad.buttonB, .b), (pad.buttonX, .x), (pad.buttonY, .y), (pad.buttonOptions, .back), (pad.buttonMenu, .start),
                (pad.leftShoulder, .leftShoulder), (pad.rightShoulder, .rightShoulder), (pad.leftTrigger, .leftTrigger), (pad.rightTrigger, .rightTrigger),
                (pad.leftThumbstickButton, .leftStick), (pad.rightThumbstickButton, .rightStick),
                (pad.dpad.up, .up), (pad.dpad.down, .down), (pad.dpad.left, .left), (pad.dpad.right, .right),
            ]
            var down: UInt32 = 0
            for (button, name) in buttons where button?.isPressed == true { down |= 1 << UInt32(name.rawValue) }
            // Up is positive here, and down is in the game.
            session.update(pad: k, buttons: down, stick: Vec2(pad.leftThumbstick.xAxis.value, -pad.leftThumbstick.yAxis.value))
        }
    }
}
