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

TestKit.test("pitch up held ramps at 4 per second and clamps at 1", function()
    local axes = KeyboardStick.advance(KeyboardStick.initial(), keys({ pitchUp = true }), 0.1)
    TestKit.expectNear(axes.pitch, 0.4, 1e-12)
    local clamped = KeyboardStick.advance(KeyboardStick.initial(), keys({ pitchUp = true }), 1)
    TestKit.expectEqual(clamped.pitch, 1)
end)

TestKit.test("pitch down held gives a negative pitch", function()
    local axes = KeyboardStick.advance(KeyboardStick.initial(), keys({ pitchDown = true }), 0.1)
    TestKit.expectNear(axes.pitch, -0.4, 1e-12)
end)

TestKit.test("roll and yaw keys drive their own axes with the right signs", function()
    local axes =
        KeyboardStick.advance(KeyboardStick.initial(), keys({ rollRight = true, yawLeft = true }), 0.1)
    TestKit.expectNear(axes.roll, 0.4, 1e-12)
    TestKit.expectNear(axes.yaw, -0.4, 1e-12)
    TestKit.expectEqual(axes.pitch, 0)
end)

TestKit.test("released axis decays at 6 per second and stops exactly at 0", function()
    local released = keys({})
    local partway = KeyboardStick.advance({ pitch = 1, roll = 0, yaw = 0 }, released, 0.1)
    TestKit.expectNear(partway.pitch, 0.4, 1e-12)
    local settled = KeyboardStick.advance({ pitch = 1, roll = 0, yaw = 0 }, released, 1)
    TestKit.expectEqual(settled.pitch, 0)
    local negative = KeyboardStick.advance({ pitch = -1, roll = 0, yaw = 0 }, released, 1)
    TestKit.expectEqual(negative.pitch, 0)
end)

TestKit.test("both keys on one axis held decay toward 0 without crossing it", function()
    local both = keys({ rollLeft = true, rollRight = true })
    local axes = { pitch = 0, roll = 0.5, yaw = 0 }
    local previous = axes.roll
    for _ = 1, 30 do
        axes = KeyboardStick.advance(axes, both, 1 / 60)
        TestKit.expectTrue(axes.roll <= previous and axes.roll >= 0, "monotonic decay to 0")
        previous = axes.roll
    end
    TestKit.expectEqual(axes.roll, 0)
end)

TestKit.test("a single huge step lands exactly on the target", function()
    local toTarget = KeyboardStick.advance({ pitch = -1, roll = 0, yaw = 0 }, keys({ pitchUp = true }), 10)
    TestKit.expectEqual(toTarget.pitch, 1)
    local toCentre = KeyboardStick.advance({ pitch = 0.7, roll = -0.3, yaw = 1 }, keys({}), 10)
    TestKit.expectEqual(toCentre.pitch, 0)
    TestKit.expectEqual(toCentre.roll, 0)
    TestKit.expectEqual(toCentre.yaw, 0)
end)

TestKit.test("manual mode is off with no keys and on with only Q held", function()
    TestKit.expectEqual(KeyboardStick.isManual(keys({})), false)
    TestKit.expectEqual(KeyboardStick.isManual(keys({ yawLeft = true })), true)
end)
