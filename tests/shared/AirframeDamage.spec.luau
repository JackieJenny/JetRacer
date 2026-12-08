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
local HALF_PROTECTION_METERS = 55
local JUST_INSIDE_RANGE_METERS = 99.9
local JUST_BEYOND_RANGE_METERS = 100.1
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

local function holdBoosting(
    airframe: Types.AirframeState,
    loadFactorG: number,
    proximityMeters: number,
    seconds: number
): Types.AirframeState
    local steps = math.floor(seconds / STEP_SECONDS + 0.5)
    local current = airframe
    for _ = 1, steps do
        current = AirframeDamage.advance(current, loadFactorG, proximityMeters, limits, STEP_SECONDS, true)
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

TestKit.test("proximity factor is 1 within 10 m, falls linearly, and is 0 from 100 m", function()
    TestKit.expectNear(AirframeDamage.proximityFactor(5, limits), 1, TOLERANCE)
    TestKit.expectNear(AirframeDamage.proximityFactor(10, limits), 1, TOLERANCE)
    TestKit.expectNear(AirframeDamage.proximityFactor(55, limits), 0.5, TOLERANCE)
    TestKit.expectNear(AirframeDamage.proximityFactor(100, limits), 0, TOLERANCE)
    TestKit.expectNear(AirframeDamage.proximityFactor(130, limits), 0, TOLERANCE)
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

TestKit.test("17 g at 55 m takes no damage and still heals at half the repair rate", function()
    local fromIntact = hold(AirframeDamage.initial(), 17, HALF_PROTECTION_METERS, 1)
    TestKit.expectEqual(fromIntact.damage, 0)
    local fromHalfDamaged = hold(damaged(0.5), 17, HALF_PROTECTION_METERS, 1)
    TestKit.expectNear(fromHalfDamaged.damage, 0.425, TOLERANCE)
end)

TestKit.test("17 g just inside 100 m takes no damage", function()
    local airframe = hold(AirframeDamage.initial(), 17, JUST_INSIDE_RANGE_METERS, 5)
    TestKit.expectEqual(airframe.damage, 0)
end)

TestKit.test("17 g at 100 m and just beyond it takes the full 0.2 damage per second", function()
    TestKit.expectNear(
        hold(AirframeDamage.initial(), 17, limits.proximityRangeMeters, 1).damage,
        0.2,
        TOLERANCE
    )
    TestKit.expectNear(hold(AirframeDamage.initial(), 17, JUST_BEYOND_RANGE_METERS, 1).damage, 0.2, TOLERANCE)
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

TestKit.test(
    "net damage rate is the full raw damage rate outside the range, and only minus healing times P inside it",
    function()
        local function netAt(loadFactorG: number, distanceMeters: number): number
            return AirframeDamage.netDamageRatePerSecond(
                loadFactorG,
                AirframeDamage.proximityFactor(distanceMeters, limits),
                limits
            )
        end
        TestKit.expectNear(netAt(17, NOTHING_NEARBY_METERS), 0.2, TOLERANCE)
        TestKit.expectNear(netAt(17, HALF_PROTECTION_METERS), -0.075, TOLERANCE)
        TestKit.expectNear(netAt(17, FULL_PROTECTION_METERS), -0.15, TOLERANCE)
        TestKit.expectNear(netAt(20, 88.75), -0.01875, TOLERANCE)
        TestKit.expectNear(netAt(20, JUST_INSIDE_RANGE_METERS), -0.15 / 90 * 0.1, TOLERANCE)
        TestKit.expectNear(netAt(20, JUST_BEYOND_RANGE_METERS), 0.5, TOLERANCE)
        TestKit.expectNear(netAt(REST_LOAD_FACTOR_G, NOTHING_NEARBY_METERS), 0, TOLERANCE)
        TestKit.expectNear(netAt(REST_LOAD_FACTOR_G, HALF_PROTECTION_METERS), -0.075, TOLERANCE)
    end
)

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

TestKit.test("boosting at 1 g with nothing nearby deals 0.15 damage per second", function()
    local airframe = holdBoosting(AirframeDamage.initial(), REST_LOAD_FACTOR_G, NOTHING_NEARBY_METERS, 1)
    TestKit.expectNear(airframe.damage, 0.15, TOLERANCE)
end)

TestKit.test("boost damage adds to over-G damage: 17 g boosting deals 0.35 per second", function()
    local airframe = holdBoosting(AirframeDamage.initial(), 17, NOTHING_NEARBY_METERS, 1)
    TestKit.expectNear(airframe.damage, 0.35, TOLERANCE)
end)

TestKit.test("boosting inside 100 m takes no damage, at full and at half proximity", function()
    TestKit.expectEqual(holdBoosting(AirframeDamage.initial(), 17, FULL_PROTECTION_METERS, 5).damage, 0)
    TestKit.expectEqual(holdBoosting(AirframeDamage.initial(), 17, HALF_PROTECTION_METERS, 5).damage, 0)
    TestKit.expectEqual(holdBoosting(AirframeDamage.initial(), 17, JUST_INSIDE_RANGE_METERS, 5).damage, 0)
end)

TestKit.test("boosting at 100 m and just beyond takes the full 0.15 damage per second", function()
    TestKit.expectNear(
        holdBoosting(AirframeDamage.initial(), REST_LOAD_FACTOR_G, limits.proximityRangeMeters, 1).damage,
        0.15,
        TOLERANCE
    )
    TestKit.expectNear(
        holdBoosting(AirframeDamage.initial(), REST_LOAD_FACTOR_G, JUST_BEYOND_RANGE_METERS, 1).damage,
        0.15,
        TOLERANCE
    )
end)

TestKit.test("a damaged airframe still heals while boosting inside the range", function()
    local airframe = holdBoosting(damaged(0.6), REST_LOAD_FACTOR_G, FULL_PROTECTION_METERS, 2)
    TestKit.expectNear(airframe.damage, 0.3, TOLERANCE)
end)

TestKit.test(
    "net damage rate with boost is the boost rate outside the range and healing only inside",
    function()
        local function boostedNetAt(loadFactorG: number, distanceMeters: number): number
            return AirframeDamage.netDamageRatePerSecond(
                loadFactorG,
                AirframeDamage.proximityFactor(distanceMeters, limits),
                limits,
                true
            )
        end
        TestKit.expectNear(boostedNetAt(REST_LOAD_FACTOR_G, NOTHING_NEARBY_METERS), 0.15, TOLERANCE)
        TestKit.expectNear(boostedNetAt(17, NOTHING_NEARBY_METERS), 0.35, TOLERANCE)
        TestKit.expectNear(boostedNetAt(17, HALF_PROTECTION_METERS), -0.075, TOLERANCE)
        TestKit.expectNear(boostedNetAt(17, FULL_PROTECTION_METERS), -0.15, TOLERANCE)
    end
)
