--!strict
local TestKit = require("../TestKit")
local CockpitHead = require("../../src/shared/Camera/CockpitHead")
local Quat = require("../../src/shared/Math/Quat")
local Vec3 = require("../../src/shared/Math/Vec3")

local TOLERANCE = 1e-9
local AIM_FRACTION = 0.7
local WORLD_UP = Vec3.new(0, 1, 0)
local LEVEL_JET = Quat.identity

local function directionFromYawPitch(yawRadians: number, pitchRadians: number): Vec3.Vec3
    return Vec3.new(
        -math.sin(yawRadians) * math.cos(pitchRadians),
        math.sin(pitchRadians),
        -math.cos(yawRadians) * math.cos(pitchRadians)
    )
end

local function targetFor(yawDegrees: number, pitchDegrees: number): CockpitHead.HeadAngles
    local aim = directionFromYawPitch(math.rad(yawDegrees), math.rad(pitchDegrees))
    return CockpitHead.targetAngles(LEVEL_JET, aim, CockpitHead.TUNING)
end

local function expectAngles(actual: CockpitHead.HeadAngles, yawDegrees: number, pitchDegrees: number)
    TestKit.expectNear(actual.yawRadians, math.rad(yawDegrees), TOLERANCE)
    TestKit.expectNear(actual.pitchRadians, math.rad(pitchDegrees), TOLERANCE)
end

local function expectVec3Near(actual: Vec3.Vec3, expected: Vec3.Vec3)
    TestKit.expectNear(actual.x, expected.x, TOLERANCE)
    TestKit.expectNear(actual.y, expected.y, TOLERANCE)
    TestKit.expectNear(actual.z, expected.z, TOLERANCE)
end

TestKit.test("aim along the nose gives zero head angles", function()
    expectAngles(targetFor(0, 0), 0, 0)
end)

TestKit.test("aim to the left turns the head left by the aim fraction", function()
    expectAngles(targetFor(30, 0), AIM_FRACTION * 30, 0)
end)

TestKit.test("aim to the right turns the head right", function()
    expectAngles(targetFor(-30, 0), -AIM_FRACTION * 30, 0)
end)

TestKit.test("aim above the nose tilts the head up and below tilts it down", function()
    expectAngles(targetFor(0, 20), 0, AIM_FRACTION * 20)
    expectAngles(targetFor(0, -20), 0, -AIM_FRACTION * 20)
end)

TestKit.test("angles are measured in the jet's body frame", function()
    local jetFacingWorldWest = Quat.fromAxisAngle(WORLD_UP, math.rad(90))
    local aimWorldNorth = Vec3.new(0, 0, -1)
    local angles = CockpitHead.targetAngles(jetFacingWorldWest, aimWorldNorth, CockpitHead.TUNING)
    expectAngles(angles, -AIM_FRACTION * 90, 0)
end)

TestKit.test("yaw clamps at the neck limit", function()
    expectAngles(targetFor(170, 0), 100, 0)
    expectAngles(targetFor(-170, 0), -100, 0)
end)

TestKit.test("pitch clamps at the down limit", function()
    expectAngles(targetFor(0, -60), 0, -30)
end)

TestKit.test("pitch clamps at the up limit", function()
    local fullFractionTuning = table.clone(CockpitHead.TUNING)
    fullFractionTuning.aimFraction = 1
    local aim = directionFromYawPitch(0, math.rad(80))
    expectAngles(CockpitHead.targetAngles(LEVEL_JET, aim, fullFractionTuning), 0, 70)
end)

TestKit.test("aim straight up in the body frame gives zero yaw", function()
    local angles = CockpitHead.targetAngles(LEVEL_JET, WORLD_UP, CockpitHead.TUNING)
    expectAngles(angles, 0, AIM_FRACTION * 90)
end)

local OVER_THE_TOP_YAW_TOLERANCE_RADIANS = 1e-4
local ROUNDING_SIDESLIP = 1e-6

local function overTheTopAim(degreesAboveNose: number, sideslip: number): Vec3.Vec3
    local pitchRadians = math.rad(degreesAboveNose)
    return Vec3.new(sideslip, math.sin(pitchRadians), -math.cos(pitchRadians))
end

TestKit.test("aim past straight up keeps the head looking up whatever the rounding", function()
    for _, degreesAboveNose in { 91, 120, -120 } do
        for _, sideslip in { ROUNDING_SIDESLIP, -ROUNDING_SIDESLIP } do
            local aim = overTheTopAim(degreesAboveNose, sideslip)
            local angles = CockpitHead.targetAngles(LEVEL_JET, aim, CockpitHead.TUNING)
            TestKit.expectNear(angles.yawRadians, 0, OVER_THE_TOP_YAW_TOLERANCE_RADIANS)
        end
    end
    local ninetyOneUp =
        CockpitHead.targetAngles(LEVEL_JET, overTheTopAim(91, ROUNDING_SIDESLIP), CockpitHead.TUNING)
    TestKit.expectNear(
        ninetyOneUp.pitchRadians,
        math.rad(AIM_FRACTION * 89),
        OVER_THE_TOP_YAW_TOLERANCE_RADIANS
    )
    local hundredTwentyDown =
        CockpitHead.targetAngles(LEVEL_JET, overTheTopAim(-120, ROUNDING_SIDESLIP), CockpitHead.TUNING)
    TestKit.expectNear(hundredTwentyDown.pitchRadians, math.rad(-30), OVER_THE_TOP_YAW_TOLERANCE_RADIANS)
end)

TestKit.test("aim behind and a little above still turns the head over the shoulder", function()
    expectAngles(targetFor(150, 30), 100, AIM_FRACTION * 30)
end)

TestKit.test("first step starts at the target", function()
    local target = targetFor(30, 10)
    local state = CockpitHead.step(nil, target, 1 / 60)
    expectAngles(state.angles, AIM_FRACTION * 30, AIM_FRACTION * 10)
    TestKit.expectEqual(state.yawRateRadiansPerSecond, 0)
    TestKit.expectEqual(state.pitchRateRadiansPerSecond, 0)
end)

TestKit.test("later steps ease toward the target without reaching it at once", function()
    local start = CockpitHead.step(nil, targetFor(0, 0), 1 / 60)
    local target = targetFor(60, 0)
    local next = CockpitHead.step(start, target, 1 / 60)
    TestKit.expectTrue(next.angles.yawRadians > 0, "moved toward the target")
    TestKit.expectTrue(next.angles.yawRadians < target.yawRadians, "has not jumped to the target")
end)

TestKit.test("look rotation turns the view the way the angles say", function()
    local lookLeft = CockpitHead.lookRotation({ yawRadians = math.rad(90), pitchRadians = 0 })
    expectVec3Near(Quat.forward(lookLeft), Vec3.new(-1, 0, 0))
    local lookUp = CockpitHead.lookRotation({ yawRadians = 0, pitchRadians = math.rad(30) })
    expectVec3Near(Quat.forward(lookUp), directionFromYawPitch(0, math.rad(30)))
end)
