--!strict
local SpeedFeel = require("../../src/shared/Camera/SpeedFeel")
local TestKit = require("../TestKit")

local FRAME_SECONDS = 1 / 60
local NOTHING_NEARBY_METERS = math.huge
local CRUISE_AIRSPEED_METERS_PER_SECOND = 140
local MACH_ONE_AIRSPEED_METERS_PER_SECOND = 340

local function settleKick(accelerationMetersPerSecondSquared: number, seconds: number): { number }
    local kick = SpeedFeel.initialKick()
    local samples = {}
    for _ = 1, math.round(seconds / FRAME_SECONDS) do
        kick = SpeedFeel.stepKick(kick, accelerationMetersPerSecondSquared, FRAME_SECONDS)
        table.insert(samples, kick.kickDegrees)
    end
    return samples
end

local function lowAndFast(airspeedMetersPerSecond: number, proximityDistanceMeters: number): (number, number)
    local speedFactor = SpeedFeel.speedFactor(airspeedMetersPerSecond)
    local terrainFactor = SpeedFeel.terrainFactor(proximityDistanceMeters)
    return speedFactor, SpeedFeel.lowAndFastIntensity(speedFactor, terrainFactor)
end

TestKit.test("speed part of the fov is 70 at rest and 90 from mach one", function()
    TestKit.expectNear(SpeedFeel.fieldOfViewDegrees(0, 0), 70, 1e-9)
    TestKit.expectNear(SpeedFeel.fieldOfViewDegrees(0.5, 0), 80, 1e-9)
    TestKit.expectNear(SpeedFeel.fieldOfViewDegrees(1, 0), 90, 1e-9)
    TestKit.expectNear(SpeedFeel.fieldOfViewDegrees(1.6, 0), 90, 1e-9)
end)

TestKit.test("accelerating widens the fov and slowing narrows it", function()
    TestKit.expectNear(SpeedFeel.kickTargetDegrees(10), 7, 1e-9)
    TestKit.expectNear(SpeedFeel.kickTargetDegrees(-5), -3.5, 1e-9)
    TestKit.expectNear(SpeedFeel.kickTargetDegrees(0), 0, 1e-9)
    TestKit.expectNear(SpeedFeel.fieldOfViewDegrees(0.5, 7), 87, 1e-9)
    TestKit.expectNear(SpeedFeel.fieldOfViewDegrees(0.5, -8), 72, 1e-9)
end)

TestKit.test("the kick is capped at plus ten and minus eight degrees", function()
    TestKit.expectNear(SpeedFeel.kickTargetDegrees(100), 10, 1e-9)
    TestKit.expectNear(SpeedFeel.kickTargetDegrees(-30), -8, 1e-9)
end)

TestKit.test("the kick eases toward its target without overshoot", function()
    for _, acceleration in { 30, -30 } do
        local target = SpeedFeel.kickTargetDegrees(acceleration)
        local samples = settleKick(acceleration, 2)
        local previousDistance = math.abs(target)
        for _, kickDegrees in samples do
            local distance = math.abs(target - kickDegrees)
            TestKit.expectTrue(distance <= previousDistance + 1e-9, "approaches monotonically")
            TestKit.expectTrue(math.abs(kickDegrees) <= math.abs(target) + 1e-9, "no overshoot")
            previousDistance = distance
        end
        local afterHalfSecond = samples[math.round(0.5 / FRAME_SECONDS)]
        TestKit.expectTrue(math.abs(target - afterHalfSecond) <= 0.05 * math.abs(target), "settled by 0.5 s")
    end
end)

TestKit.test("speed and terrain factors run from zero to one in the right direction", function()
    TestKit.expectNear(SpeedFeel.speedFactor(150), 0, 1e-9)
    TestKit.expectNear(SpeedFeel.speedFactor(245), 0.5, 1e-9)
    TestKit.expectNear(SpeedFeel.speedFactor(340), 1, 1e-9)
    TestKit.expectNear(SpeedFeel.speedFactor(600), 1, 1e-9)
    TestKit.expectNear(SpeedFeel.terrainFactor(NOTHING_NEARBY_METERS), 0, 1e-9)
    TestKit.expectNear(SpeedFeel.terrainFactor(100), 0, 1e-9)
    TestKit.expectNear(SpeedFeel.terrainFactor(55), 0.5, 1e-9)
    TestKit.expectNear(SpeedFeel.terrainFactor(10), 1, 1e-9)
    TestKit.expectNear(SpeedFeel.terrainFactor(0), 1, 1e-9)
end)

TestKit.test("low and fast intensity is zero in open sky at any speed", function()
    for _, airspeed in { 100, 245, 340, 600 } do
        local _, intensity = lowAndFast(airspeed, NOTHING_NEARBY_METERS)
        TestKit.expectNear(intensity, 0, 1e-9)
    end
    local _, slowAndLow = lowAndFast(CRUISE_AIRSPEED_METERS_PER_SECOND, 5)
    TestKit.expectNear(slowAndLow, 0, 1e-9)
end)

TestKit.test("colour boost is zero at cruise", function()
    local speedFactor, intensity = lowAndFast(CRUISE_AIRSPEED_METERS_PER_SECOND, 5)
    local boost = SpeedFeel.colorBoost(speedFactor, intensity)
    TestKit.expectNear(boost.contrast + boost.saturation, 0, 1e-9)
end)

TestKit.test("open sky at mach one gives the speed colour boost only", function()
    local speedFactor, intensity = lowAndFast(MACH_ONE_AIRSPEED_METERS_PER_SECOND, NOTHING_NEARBY_METERS)
    local boost = SpeedFeel.colorBoost(speedFactor, intensity)
    TestKit.expectNear(boost.contrast, 0.12, 1e-9)
    TestKit.expectNear(boost.saturation, 0.15, 1e-9)
end)

TestKit.test("colour boost reaches and never passes its cap", function()
    for _, airspeed in { 340, 400, 800 } do
        for _, distance in { 10, 5, 0 } do
            local speedFactor, intensity = lowAndFast(airspeed, distance)
            local boost = SpeedFeel.colorBoost(speedFactor, intensity)
            TestKit.expectNear(boost.contrast, 0.17, 1e-9)
            TestKit.expectNear(boost.saturation, 0.15, 1e-9)
        end
    end
end)

TestKit.test("eased drive moves toward its target without passing it", function()
    local value = 0
    for _ = 1, 30 do
        local nextValue = SpeedFeel.easedTowards(value, 1, FRAME_SECONDS)
        TestKit.expectTrue(nextValue > value and nextValue <= 1, "rises toward the target")
        value = nextValue
    end
    TestKit.expectTrue(value > 0.95, "mostly there within 0.5 s")
    TestKit.expectNear(SpeedFeel.easedTowards(0.4, 1, 0), 0.4, 1e-9)
end)
