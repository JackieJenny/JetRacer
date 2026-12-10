--!strict
local TestKit = require("../TestKit")
local KeyboardStick = require("../../src/shared/Control/KeyboardStick")

local function keys(held: { [string]: boolean }): KeyboardStick.KeyStates
    return {
        pitchDown = held.pitchDown == true,
        pitchUp = held.pitchUp == true,
        rollLeft = held.rollLeft == true,
        rollRight = held.rollRight == true,
        yawLeft = held.yawLeft == true,
        yawRight = held.yawRight == true,
    }
end

local function instructor(pitch: number, roll: number, yaw: number): KeyboardStick.AxisValues
    return { pitch = pitch, roll = roll, yaw = yaw }
end

local ROLL_BANK_HOLD_SECONDS = 0.75
local FRAME_SECONDS = 1 / 60

local function axisMix(
    keyValue: number,
    authority: number,
    held: boolean,
    lastOutput: number,
    releaseHoldSecondsRemaining: number
): KeyboardStick.AxisMix
    return {
        keyValue = keyValue,
        authority = authority,
        held = held,
        lastOutput = lastOutput,
        releaseHoldSecondsRemaining = releaseHoldSecondsRemaining,
    }
end

local function rollHeldRight(): KeyboardStick.AxisMix
    return axisMix(1, 1, true, 1, ROLL_BANK_HOLD_SECONDS)
end

local function rollHoldFinished(): KeyboardStick.AxisMix
    return axisMix(1, 1, false, 1, 0)
end

local function stateWithRoll(rollMix: KeyboardStick.AxisMix): KeyboardStick.MixState
    local state = KeyboardStick.initial()
    state.roll = rollMix
    return state
end

TestKit.test("with no keys the output is exactly the instructor on every axis", function()
    local _, output =
        KeyboardStick.mix(KeyboardStick.initial(), keys({}), instructor(0.31, -0.62, 0.17), 1 / 60)
    TestKit.expectEqual(output.pitch, 0.31)
    TestKit.expectEqual(output.roll, -0.62)
    TestKit.expectEqual(output.yaw, 0.17)
end)

TestKit.test("pressing a key seeds from the last output and ramps toward the key at 4 per second", function()
    local state = KeyboardStick.mix(KeyboardStick.initial(), keys({}), instructor(0, 0.6, 0), 1 / 60)
    local _, output = KeyboardStick.mix(state, keys({ rollRight = true }), instructor(0, 0.6, 0), 0.05)
    TestKit.expectNear(output.roll, 0.8, 1e-12)
end)

TestKit.test("pressing the opposite key ramps down from the seeded output", function()
    local state = KeyboardStick.mix(KeyboardStick.initial(), keys({}), instructor(0, 0.6, 0), 1 / 60)
    local _, output = KeyboardStick.mix(state, keys({ rollLeft = true }), instructor(0, 0.6, 0), 0.1)
    TestKit.expectNear(output.roll, 0.2, 1e-12)
end)

TestKit.test("a held key on one axis leaves the other axes exactly on the instructor", function()
    local rollRightHeld = keys({ rollRight = true })
    local steady = instructor(0.44, -0.2, -0.13)
    local state, output = KeyboardStick.mix(KeyboardStick.initial(), rollRightHeld, steady, 1 / 60)
    for _ = 2, 30 do
        state, output = KeyboardStick.mix(state, rollRightHeld, steady, 1 / 60)
    end
    TestKit.expectEqual(output.roll, 1)
    TestKit.expectEqual(output.pitch, 0.44)
    TestKit.expectEqual(output.yaw, -0.13)
end)

TestKit.test("after the bank hold, roll blends back to the instructor at 6 per second", function()
    local released = stateWithRoll(rollHoldFinished())
    local partway, partwayOutput = KeyboardStick.mix(released, keys({}), instructor(0, 0, 0), 0.1)
    TestKit.expectNear(partway.roll.authority, 0.4, 1e-12)
    TestKit.expectNear(partway.roll.keyValue, 0.4, 1e-12)
    TestKit.expectNear(partwayOutput.roll, 0.16, 1e-12)
    local _, settledOutput = KeyboardStick.mix(released, keys({}), instructor(0, -0.35, 0), 1)
    TestKit.expectEqual(settledOutput.roll, -0.35)
end)

TestKit.test("the release blend has no jump from one frame to the next", function()
    local state = stateWithRoll(rollHeldRight())
    local previousOutput = 1
    local frameSeconds = FRAME_SECONDS
    local largestKeyToInstructorGap = 2
    local releaseRatePerSecond = 6
    local largestStepAllowed = releaseRatePerSecond * frameSeconds * (largestKeyToInstructorGap + 1)
    for _ = 1, 90 do
        local output
        state, output = KeyboardStick.mix(state, keys({}), instructor(0, -0.5, 0), frameSeconds)
        TestKit.expectTrue(
            math.abs(output.roll - previousOutput) <= largestStepAllowed,
            "smooth release step"
        )
        previousOutput = output.roll
    end
    TestKit.expectEqual(previousOutput, -0.5)
end)

TestKit.test("re-pressing mid-blend moves at most 4 times dt from the previous output", function()
    local state = stateWithRoll(rollHeldRight())
    local releaseOutput
    state, releaseOutput = KeyboardStick.mix(state, keys({}), instructor(0, -0.5, 0), 0.05)
    local frameSeconds = 1 / 60
    local _, pressOutput =
        KeyboardStick.mix(state, keys({ rollLeft = true }), instructor(0, -0.5, 0), frameSeconds)
    TestKit.expectTrue(
        math.abs(pressOutput.roll - releaseOutput.roll) <= 4 * frameSeconds + 1e-12,
        "no jump on re-press"
    )
end)

TestKit.test("both keys on one axis decay toward 0 without crossing it and keep authority", function()
    local both = keys({ rollLeft = true, rollRight = true })
    local state = stateWithRoll(axisMix(0.5, 1, true, 0.5, ROLL_BANK_HOLD_SECONDS))
    local previous = 0.5
    for _ = 1, 30 do
        local output
        state, output = KeyboardStick.mix(state, both, instructor(0, 0.9, 0), 1 / 60)
        TestKit.expectTrue(output.roll <= previous and output.roll >= 0, "monotonic decay to 0")
        TestKit.expectEqual(state.roll.authority, 1)
        previous = output.roll
    end
    TestKit.expectEqual(previous, 0)
end)

TestKit.test("a single huge step lands every value exactly on its target", function()
    local pressed = KeyboardStick.mix(KeyboardStick.initial(), keys({}), instructor(-1, 0, 0), 1 / 60)
    local heldState, heldOutput =
        KeyboardStick.mix(pressed, keys({ pitchUp = true }), instructor(-1, 0, 0), 10)
    TestKit.expectEqual(heldOutput.pitch, 1)
    TestKit.expectEqual(heldState.pitch.authority, 1)
    local releasedState, releasedOutput = KeyboardStick.mix(heldState, keys({}), instructor(0.25, 0, 0), 10)
    TestKit.expectEqual(releasedOutput.pitch, 0.25)
    TestKit.expectEqual(releasedState.pitch.authority, 0)
    TestKit.expectEqual(releasedState.pitch.keyValue, 0)
end)

TestKit.test("releasing a roll key holds the bank for 0.75 s, then hands roll back", function()
    local state = stateWithRoll(rollHeldRight())
    local output
    local instructorRoll = instructor(0, -0.5, 0)
    for _ = 1, 42 do
        state, output = KeyboardStick.mix(state, keys({}), instructorRoll, FRAME_SECONDS)
    end
    TestKit.expectEqual(state.roll.authority, 1)
    TestKit.expectEqual(output.roll, 0)
    for _ = 1, 30 do
        state, output = KeyboardStick.mix(state, keys({}), instructorRoll, FRAME_SECONDS)
    end
    TestKit.expectEqual(state.roll.authority, 0)
    TestKit.expectEqual(output.roll, -0.5)
end)

TestKit.test("a long frame spends the rest of the bank hold, then blends", function()
    local state = stateWithRoll(rollHeldRight())
    local released, output =
        KeyboardStick.mix(state, keys({}), instructor(0, 0, 0), ROLL_BANK_HOLD_SECONDS + 0.1)
    TestKit.expectNear(released.roll.authority, 0.4, 1e-12)
    TestKit.expectEqual(released.roll.releaseHoldSecondsRemaining, 0)
    TestKit.expectEqual(output.roll, 0)
end)

TestKit.test("pitch and yaw keys hand back at once with no hold", function()
    local held = KeyboardStick.mix(
        KeyboardStick.initial(),
        keys({ pitchUp = true, yawLeft = true }),
        instructor(0, 0, 0),
        10
    )
    local released = KeyboardStick.mix(held, keys({}), instructor(0, 0, 0), 0.1)
    TestKit.expectNear(released.pitch.authority, 0.4, 1e-12)
    TestKit.expectNear(released.yaw.authority, 0.4, 1e-12)
end)

TestKit.test("heldAxes reports only the axes with a key down", function()
    local none = KeyboardStick.heldAxes(keys({}))
    TestKit.expectEqual(none.pitch, false)
    TestKit.expectEqual(none.roll, false)
    TestKit.expectEqual(none.yaw, false)
    local some = KeyboardStick.heldAxes(keys({ yawLeft = true, pitchDown = true }))
    TestKit.expectEqual(some.pitch, true)
    TestKit.expectEqual(some.roll, false)
    TestKit.expectEqual(some.yaw, true)
end)
