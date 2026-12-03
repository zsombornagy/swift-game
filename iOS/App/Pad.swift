import EmberwickCore
import GameController

/// A gamepad, with the same buttons as on a Mac.
@MainActor
final class Pad {
    private var before: Buttons = []
    private var lookBefore = false

    /// `used` says whether the player touched it just now.
    func read() -> (move: Vec2, held: Buttons, changesLook: Bool, used: Bool) {
        guard let pad = GCController.controllers().lazy.compactMap({ $0.extendedGamepad }).first else {
            before = []
            lookBefore = false
            return (.zero, [], false, false)
        }
        var held: Buttons = []
        let buttons: [(GCControllerButtonInput?, Buttons)] = [
            (pad.buttonX, .attack), (pad.buttonB, .roll), (pad.buttonA, .interact), (pad.buttonY, .drink), (pad.buttonOptions, .map), (pad.buttonMenu, .pause),
        ]
        for (button, meaning) in buttons where button?.isPressed == true { held.insert(meaning) }
        // Up is positive here, and down is in the game.
        let stick = Vec2(pad.leftThumbstick.xAxis.value, -pad.leftThumbstick.yAxis.value), cross = Vec2(pad.dpad.xAxis.value, -pad.dpad.yAxis.value)
        let move = cross.length > 0.25 ? cross : stick.length > 0.25 ? stick : .zero
        let look = pad.rightShoulder.isPressed
        defer { (before, lookBefore) = (held, look) }
        return (move, held, look && !lookBefore, move != .zero || !held.subtracting(before).isEmpty || look && !lookBefore)
    }
}
