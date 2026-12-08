--!strict
local TestKit = require("../TestKit")
local F16 = require("../../src/shared/Aircraft/F16")
local Engine = require("../../src/shared/FlightModel/Engine")
local Atmosphere = require("../../src/shared/Atmosphere")

local FULL_THROTTLE = 1
local SEA_LEVEL_DENSITY_RATIO = 1
local THIN_AIR_DENSITY_RATIO = 0.8
local STATIC_MACH = 0
local STEP_SECONDS = 1 / 240
local AFTERBURNER_THRESHOLD_SPOOL = 0.9

local function spoolAfter(seconds: number, throttle: number): number
    local spool = 0
    for _ = 1, math.floor(seconds / STEP_SECONDS + 0.5) do
        spool = Engine.advanceSpool(spool, throttle, F16, STEP_SECONDS)
    end
    return spool
end

TestKit.test("spool lags a full throttle step for one second", function()
    TestKit.expectTrue(
        spoolAfter(1, FULL_THROTTLE) < AFTERBURNER_THRESHOLD_SPOOL,
        "spool below 0.9 after 1 s"
    )
    TestKit.expectTrue(spoolAfter(1, FULL_THROTTLE) > 0, "spool rises after 1 s")
end)

TestKit.test("spool reaches full throttle within ten seconds", function()
    TestKit.expectTrue(spoolAfter(10, FULL_THROTTLE) > 0.99, "spool above 0.99 after 10 s")
end)

TestKit.test("spool follows the time constant of a first-order lag", function()
    local expected = 1 - math.exp(-1 / F16.spoolTimeConstantSec)
    TestKit.expectNear(spoolAfter(1, FULL_THROTTLE), expected, 1e-9)
end)

TestKit.test("spool decays toward idle when throttle is cut", function()
    local spool = Engine.advanceSpool(1, 0, F16, 1)
    TestKit.expectTrue(spool < 1 and spool > 0, "spool partially decays")
end)

TestKit.test("full spool gives sea level static afterburner thrust", function()
    TestKit.expectNear(Engine.thrust(1, STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16), 129000, 1)
end)

TestKit.test("spool 0.9 gives sea level static military thrust", function()
    TestKit.expectNear(Engine.thrust(0.9, STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16), 79000, 1)
end)

TestKit.test("thrust below 0.9 spool is linear from zero", function()
    TestKit.expectNear(Engine.thrust(0, STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16), 0, 1e-9)
    TestKit.expectNear(Engine.thrust(0.45, STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16), 39500, 1)
end)

TestKit.test("thrust blends military to afterburner above 0.9 spool", function()
    TestKit.expectNear(Engine.thrust(0.95, STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16), 104000, 1)
end)

TestKit.test("thrust follows the Mach tables", function()
    TestKit.expectNear(Engine.thrust(0.9, 0.6, SEA_LEVEL_DENSITY_RATIO, F16), 76000, 1)
    TestKit.expectNear(Engine.thrust(1, 0.9, SEA_LEVEL_DENSITY_RATIO, F16), 141000, 1)
end)

TestKit.test("thrust falls with density ratio", function()
    local thin = Engine.thrust(1, STATIC_MACH, THIN_AIR_DENSITY_RATIO, F16)
    local thick = Engine.thrust(1, STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16)
    TestKit.expectTrue(thin < thick, "thrust at 0.8 density ratio is lower")
    TestKit.expectNear(thin, 0.8 * thick, 1e-6)
end)

TestKit.test("spool beyond the ends of the range clamps to idle and full afterburner", function()
    local fullAfterburnerN = Engine.thrust(1, STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16)
    TestKit.expectEqual(Engine.thrust(3, STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16), fullAfterburnerN)
    TestKit.expectEqual(Engine.thrust(-2, STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16), 0)
end)

TestKit.test("density ratio clamps to the range the atmosphere can produce", function()
    local densestRatio = Atmosphere.densityAt(-math.huge) / Atmosphere.densityAt(0)
    local densestThrustN = Engine.thrust(1, STATIC_MACH, densestRatio, F16)
    TestKit.expectEqual(Engine.thrust(1, STATIC_MACH, 50, F16), densestThrustN)
    TestKit.expectEqual(Engine.thrust(1, STATIC_MACH, -1, F16), 0)
end)

TestKit.test("boost adds the afterburner thrust times one less than the multiplier", function()
    local expectedN = 129000 * (F16.boostThrustMultiplier - 1)
    TestKit.expectNear(Engine.boostThrust(STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16), expectedN, 1e-6)
end)

TestKit.test("boost thrust falls with air density", function()
    local seaLevelN = Engine.boostThrust(STATIC_MACH, SEA_LEVEL_DENSITY_RATIO, F16)
    local thinAirN = Engine.boostThrust(STATIC_MACH, THIN_AIR_DENSITY_RATIO, F16)
    TestKit.expectNear(thinAirN, seaLevelN * THIN_AIR_DENSITY_RATIO, 1e-6)
end)
