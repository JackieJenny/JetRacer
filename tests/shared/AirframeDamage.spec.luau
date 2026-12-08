--!strict
local AirframeDamage = require("../../src/shared/FlightModel/AirframeDamage")
local F16 = require("../../src/shared/Aircraft/F16")
local TestKit = require("../TestKit")
local Types = require("../../src/shared/Types")

local STEP_SECONDS = 1 / 240
local TOLERANCE = 1e-6
local limits = F16.airframe
local NOTHING_NEARBY_METERS = math.huge
local FULL_PROTECTION_METERS = 10
local HALF_PROTECTION_METERS = 30
local REST_LOAD_FACTOR_G = 1

local function hold(
    airframe: Types.AirframeState,
    loadFactorG: number,
    proximityMeters: number,
    seconds: number
): Types.AirframeState
    local steps = math.floor(seconds / STEP_SECONDS + 0.5)
    local current = airframe
    for _ = 1, steps do
        current = AirframeDamage.advance(current, loadFactorG, proximityMeters, limits, STEP_SECONDS)
    end
    return current
end

local function damaged(damage: number): Types.AirframeState
    return { damage = damage, destroyed = false }
end

TestKit.test("initial airframe is undamaged and intact", function()
    local airframe = AirframeDamage.initial()
    TestKit.expectEqual(airframe.damage, 0)
    TestKit.expectEqual(airframe.destroyed, false)
end)

TestKit.test("proximity factor is 1 within 10 m, falls linearly, and is 0 from 50 m", function()
    TestKit.expectNear(AirframeDamage.proximityFactor(5, limits), 1, TOLERANCE)
    TestKit.expectNear(AirframeDamage.proximityFactor(10, limits), 1, TOLERANCE)
    TestKit.expectNear(AirframeDamage.proximityFactor(30, limits), 0.5, TOLERANCE)
    TestKit.expectNear(AirframeDamage.proximityFactor(50, limits), 0, TOLERANCE)
    TestKit.expectNear(AirframeDamage.proximityFactor(80, limits), 0, TOLERANCE)
    TestKit.expectNear(AirframeDamage.proximityFactor(math.huge, limits), 0, TOLERANCE)
end)

TestKit.test("17 g with nothing nearby deals 0.2 damage per second", function()
    local airframe = hold(AirframeDamage.initial(), 17, NOTHING_NEARBY_METERS, 1)
    TestKit.expectNear(airframe.damage, 0.2, TOLERANCE)
end)

TestKit.test("14.9 g for 10 seconds deals no damage", function()
    local airframe = hold(AirframeDamage.initial(), 14.9, NOTHING_NEARBY_METERS, 10)
    TestKit.expectEqual(airframe.damage, 0)
end)

TestKit.test("exactly 15 g for 10 seconds with nothing nearby deals no damage", function()
    local airframe = hold(AirframeDamage.initial(), 15, NOTHING_NEARBY_METERS, 10)
    TestKit.expectEqual(airframe.damage, 0)
end)

TestKit.test("exactly -5 g for 10 seconds with nothing nearby deals no damage", function()
    local airframe = hold(AirframeDamage.initial(), -5, NOTHING_NEARBY_METERS, 10)
    TestKit.expectEqual(airframe.damage, 0)
end)

TestKit.test("15.5 g for 1 second with nothing nearby deals 0.05 damage", function()
    local airframe = hold(AirframeDamage.initial(), 15.5, NOTHING_NEARBY_METERS, 1)
    TestKit.expectNear(airframe.damage, 0.05, TOLERANCE)
end)

TestKit.test("-5.5 g for 1 second with nothing nearby deals 0.05 damage", function()
    local airframe = hold(AirframeDamage.initial(), -5.5, NOTHING_NEARBY_METERS, 1)
    TestKit.expectNear(airframe.damage, 0.05, TOLERANCE)
end)

TestKit.test("-6 g with nothing nearby deals 0.1 damage per second", function()
    local airframe = hold(AirframeDamage.initial(), -6, NOTHING_NEARBY_METERS, 1)
    TestKit.expectNear(airframe.damage, 0.1, TOLERANCE)
end)

TestKit.test("17 g at 10 m is fully protected", function()
    local airframe = hold(AirframeDamage.initial(), 17, FULL_PROTECTION_METERS, 5)
    TestKit.expectEqual(airframe.damage, 0)
end)

TestKit.test("17 g at 30 m nets 0.025 per second: half the damage minus half the healing", function()
    local fromIntact = hold(AirframeDamage.initial(), 17, HALF_PROTECTION_METERS, 1)
    TestKit.expectNear(fromIntact.damage, 0.025, TOLERANCE)
    local fromHalfDamaged = hold(damaged(0.5), 17, HALF_PROTECTION_METERS, 1)
    TestKit.expectNear(fromHalfDamaged.damage, 0.525, TOLERANCE)
end)

TestKit.test("a damaged airframe heals 0.15 per second near terrain at 1 g", function()
    local airframe = hold(damaged(0.6), REST_LOAD_FACTOR_G, FULL_PROTECTION_METERS, 2)
    TestKit.expectNear(airframe.damage, 0.3, TOLERANCE)
end)

TestKit.test("healing never takes damage below 0", function()
    local airframe = hold(AirframeDamage.initial(), REST_LOAD_FACTOR_G, 5, 1)
    TestKit.expectEqual(airframe.damage, 0)
end)

TestKit.test(
    "a huge step at 30 g clamps damage to exactly 1 and destroys, and destruction latches",
    function()
        local airframe =
            AirframeDamage.advance(AirframeDamage.initial(), 30, NOTHING_NEARBY_METERS, limits, 10)
        TestKit.expectEqual(airframe.damage, 1)
        TestKit.expectEqual(airframe.destroyed, true)
        local healing = hold(airframe, REST_LOAD_FACTOR_G, 5, 10)
        TestKit.expectEqual(healing.destroyed, true)
    end
)

TestKit.test("net damage rate is the raw damage rate times (1 - P) minus healing times P", function()
    local function netAt(loadFactorG: number, distanceMeters: number): number
        return AirframeDamage.netDamageRatePerSecond(
            loadFactorG,
            AirframeDamage.proximityFactor(distanceMeters, limits),
            limits
        )
    end
    TestKit.expectNear(netAt(17, NOTHING_NEARBY_METERS), 0.2, TOLERANCE)
    TestKit.expectNear(netAt(17, HALF_PROTECTION_METERS), 0.025, TOLERANCE)
    TestKit.expectNear(netAt(17, FULL_PROTECTION_METERS), -0.15, TOLERANCE)
    TestKit.expectNear(netAt(20, 45), 0.4375 - 0.01875, TOLERANCE)
    TestKit.expectNear(netAt(REST_LOAD_FACTOR_G, NOTHING_NEARBY_METERS), 0, TOLERANCE)
    TestKit.expectNear(netAt(REST_LOAD_FACTOR_G, HALF_PROTECTION_METERS), -0.075, TOLERANCE)
end)

TestKit.test("damage just below 1 is not destroyed after a tiny step at 1 g with nothing nearby", function()
    local airframe =
        AirframeDamage.advance(damaged(0.99), REST_LOAD_FACTOR_G, NOTHING_NEARBY_METERS, limits, STEP_SECONDS)
    TestKit.expectEqual(airframe.damage, 0.99)
    TestKit.expectEqual(airframe.destroyed, false)
end)

TestKit.test("advance does not mutate its input", function()
    local airframe = damaged(0.4)
    AirframeDamage.advance(airframe, 25, NOTHING_NEARBY_METERS, limits, STEP_SECONDS)
    TestKit.expectEqual(airframe.damage, 0.4)
    TestKit.expectEqual(airframe.destroyed, false)
end)
