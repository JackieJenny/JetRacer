--!strict
local TestKit = require("../TestKit")
local Vec3 = require("../../src/shared/Math/Vec3")
local Quat = require("../../src/shared/Math/Quat")
local Types = require("../../src/shared/Types")
local F16 = require("../../src/shared/Aircraft/F16")
local Simulator = require("../../src/shared/FlightModel/Simulator")
local MouseAimInstructor = require("../../src/shared/Control/MouseAimInstructor")

local START_POSITION = Vec3.new(0, 1000, 0)
local CRUISE_AIRSPEED_METERS_PER_SECOND = 250
local CRUISE_THROTTLE = 0.8
local WORLD_UP = Vec3.new(0, 1, 0)
local NEUTRAL_STICK_TOLERANCE = 0.05
local BEHIND_MINIMUM_PITCH = 0.5
local TRACKING_TOLERANCE_RAD = math.rad(5)
local MAXIMUM_OVERSHOOT_RAD = math.rad(10)
local TURN_AIM_OFFSET_RAD = math.rad(60)
local TURN_DEADLINE_SECONDS = 8
local CLIMB_AIM_OFFSET_RAD = math.rad(30)
local CLIMB_DEADLINE_SECONDS = 6
local OFF_BEHIND_AIM = Vec3.normalize(Vec3.new(0.01, 0, 1), Vec3.zero)
local OFF_BEHIND_SECONDS = 25
local HIGH_ALTITUDE_METERS = 3000
local SLOW_AIRSPEED_METERS_PER_SECOND = 150
local CAPTURED_DRIFT_LIMIT_RAD = math.rad(10)
local INVERTED_RECOVERY_DEADLINE_SECONDS = 6
local MAXIMUM_ROLL_REVERSALS = 1
local ROLL_REVERSAL_STICK_THRESHOLD = 0.25
local UPRIGHT_BANK_TOLERANCE_RAD = math.rad(10)
local BODY_ROLL_AXIS = Vec3.new(0, 0, -1)
local ALTERED_MAX_POSITIVE_G = 7
local ALTERED_MAX_NEGATIVE_G = -2
local ALTERED_MAX_ROLL_RATE_RAD_PER_SEC = 2
local MAPPING_TOLERANCE = 1e-9
local MAPPING_AIM_OFFSET_RAD = math.rad(2)

type TrackingResult = { secondsToTrack: number?, worstOvershootRad: number }

local function cruiseState(): Types.FlightState
    return Simulator.initialState(START_POSITION, Quat.identity, CRUISE_AIRSPEED_METERS_PER_SECOND)
end

local function rotatedNose(axis: Vec3.Vec3, angleRad: number): Vec3.Vec3
    return Quat.rotate(Quat.fromAxisAngle(axis, angleRad), Quat.forward(Quat.identity))
end

local function aimRightOfNose(angleRad: number): Vec3.Vec3
    return rotatedNose(WORLD_UP, -angleRad)
end

local function aimAboveNose(angleRad: number): Vec3.Vec3
    return rotatedNose(Vec3.new(1, 0, 0), angleRad)
end

local function computeAt(aim: Vec3.Vec3): Types.StickInputs
    return (
        MouseAimInstructor.compute(
            cruiseState(),
            aim,
            CRUISE_THROTTLE,
            false,
            F16,
            MouseAimInstructor.initialMemory()
        )
    )
end

local function configWithLimits(limits: Types.FlyByWireLimits): Types.AircraftConfig
    local config = table.clone(F16)
    config.fbw = limits
    return config
end

local function alteredLimits(): Types.FlyByWireLimits
    return {
        maxPositiveG = ALTERED_MAX_POSITIVE_G,
        maxNegativeG = ALTERED_MAX_NEGATIVE_G,
        maxAoaRad = F16.fbw.maxAoaRad,
        maxRollRateRadPerSec = ALTERED_MAX_ROLL_RATE_RAD_PER_SEC,
    }
end

local function computeWith(aim: Vec3.Vec3, config: Types.AircraftConfig): Types.StickInputs
    return (
        MouseAimInstructor.compute(
            cruiseState(),
            aim,
            CRUISE_THROTTLE,
            false,
            config,
            MouseAimInstructor.initialMemory()
        )
    )
end

local function computeBraking(aim: Vec3.Vec3): Types.StickInputs
    return (
        MouseAimInstructor.compute(
            cruiseState(),
            aim,
            CRUISE_THROTTLE,
            true,
            F16,
            MouseAimInstructor.initialMemory()
        )
    )
end

local function angleBetween(a: Vec3.Vec3, b: Vec3.Vec3): number
    return math.atan2(Vec3.length(Vec3.cross(a, b)), Vec3.dot(a, b))
end

local function offsetFromAim(nose: Vec3.Vec3, aim: Vec3.Vec3): Vec3.Vec3
    return Vec3.sub(nose, Vec3.scale(aim, Vec3.dot(nose, aim)))
end

local function flyTowards(aim: Vec3.Vec3, seconds: number): TrackingResult
    local state = cruiseState()
    local initialOffset = offsetFromAim(Quat.forward(state.orientation), aim)
    local memory = MouseAimInstructor.initialMemory()
    local secondsToTrack: number? = nil
    local worstOvershootRad = 0
    for _ = 1, math.floor(seconds / Simulator.TIMESTEP + 0.5) do
        local inputs
        inputs, memory = MouseAimInstructor.compute(state, aim, CRUISE_THROTTLE, false, F16, memory)
        state = Simulator.step(state, inputs, F16, math.huge).state
        local nose = Quat.forward(state.orientation)
        local angleRad = angleBetween(nose, aim)
        if secondsToTrack == nil and angleRad < TRACKING_TOLERANCE_RAD then
            secondsToTrack = state.simTime
        end
        if Vec3.dot(offsetFromAim(nose, aim), initialOffset) < 0 then
            worstOvershootRad = math.max(worstOvershootRad, angleRad)
        end
    end
    return { secondsToTrack = secondsToTrack, worstOvershootRad = worstOvershootRad }
end

local function expectTracks(aim: Vec3.Vec3, deadlineSeconds: number)
    local result = flyTowards(aim, deadlineSeconds * 2)
    local secondsToTrack = result.secondsToTrack
    TestKit.expectTrue(
        secondsToTrack ~= nil and secondsToTrack <= deadlineSeconds,
        string.format(
            "nose within 5 degrees of aim by %g s (got %s)",
            deadlineSeconds,
            tostring(secondsToTrack)
        )
    )
    TestKit.expectTrue(
        result.worstOvershootRad <= MAXIMUM_OVERSHOOT_RAD,
        string.format("overshoot %.2f degrees stays within 10", math.deg(result.worstOvershootRad))
    )
end

TestKit.test("aim on the nose leaves the stick neutral", function()
    local inputs = computeAt(Quat.forward(Quat.identity))
    TestKit.expectTrue(math.abs(inputs.pitch) < NEUTRAL_STICK_TOLERANCE, "pitch near neutral")
    TestKit.expectTrue(math.abs(inputs.roll) < NEUTRAL_STICK_TOLERANCE, "roll near neutral")
    TestKit.expectTrue(math.abs(inputs.yaw) < NEUTRAL_STICK_TOLERANCE, "yaw near neutral")
end)

TestKit.test("aim 30 degrees right rolls right", function()
    TestKit.expectTrue(computeAt(aimRightOfNose(math.rad(30))).roll > 0, "roll stick right")
end)

TestKit.test("aim 20 degrees up pulls", function()
    TestKit.expectTrue(computeAt(aimAboveNose(math.rad(20))).pitch > 0, "pitch stick back")
end)

TestKit.test("aim_directly_behind", function()
    local behind = Vec3.scale(Quat.forward(Quat.identity), -1)
    local first = computeAt(behind)
    local second = computeAt(behind)
    TestKit.expectFinite(first.pitch, "pitch")
    TestKit.expectFinite(first.roll, "roll")
    TestKit.expectFinite(first.yaw, "yaw")
    TestKit.expectTrue(math.abs(first.pitch) > BEHIND_MINIMUM_PITCH, "commits to a hard pitch")
    TestKit.expectEqual(second.pitch, first.pitch)
    TestKit.expectEqual(second.roll, first.roll)
    TestKit.expectEqual(second.yaw, first.yaw)
end)

TestKit.test("closed_loop_tracks", function()
    expectTracks(aimRightOfNose(TURN_AIM_OFFSET_RAD), TURN_DEADLINE_SECONDS)
end)

TestKit.test("closed loop tracks an aim 30 degrees above level", function()
    expectTracks(aimAboveNose(CLIMB_AIM_OFFSET_RAD), CLIMB_DEADLINE_SECONDS)
end)

local function worstDriftAfterCapture(start: Types.FlightState, aim: Vec3.Vec3, seconds: number): number?
    local state = start
    local memory = MouseAimInstructor.initialMemory()
    local worstDriftRad: number? = nil
    for _ = 1, math.floor(seconds / Simulator.TIMESTEP + 0.5) do
        local inputs
        inputs, memory = MouseAimInstructor.compute(state, aim, CRUISE_THROTTLE, false, F16, memory)
        state = Simulator.step(state, inputs, F16, math.huge).state
        local angleRad = angleBetween(Quat.forward(state.orientation), aim)
        if worstDriftRad ~= nil then
            worstDriftRad = math.max(worstDriftRad, angleRad)
        elseif angleRad < TRACKING_TOLERANCE_RAD then
            worstDriftRad = angleRad
        end
    end
    return worstDriftRad
end

local function expectSettlesOffBehind(position: Vec3.Vec3, airspeed: number)
    local start = Simulator.initialState(position, Quat.identity, airspeed)
    local worstDriftRad = worstDriftAfterCapture(start, OFF_BEHIND_AIM, OFF_BEHIND_SECONDS)
    TestKit.expectTrue(
        worstDriftRad ~= nil and worstDriftRad <= CAPTURED_DRIFT_LIMIT_RAD,
        string.format(
            "at %d m, %d m/s the nose captures the aim and stays within 10 degrees (worst %s)",
            position.y,
            airspeed,
            if worstDriftRad then string.format("%.2f deg", math.deg(worstDriftRad)) else "never captured"
        )
    )
end

TestKit.test("closed loop settles on an aim just off directly behind", function()
    expectSettlesOffBehind(START_POSITION, CRUISE_AIRSPEED_METERS_PER_SECOND)
    expectSettlesOffBehind(Vec3.new(0, HIGH_ALTITUDE_METERS, 0), SLOW_AIRSPEED_METERS_PER_SECOND)
end)

TestKit.test("closed loop rolls an inverted jet upright onto an aim ahead", function()
    local aim = Quat.forward(Quat.identity)
    local state = Simulator.initialState(
        START_POSITION,
        Quat.fromAxisAngle(BODY_ROLL_AXIS, math.pi),
        CRUISE_AIRSPEED_METERS_PER_SECOND
    )
    local memory = MouseAimInstructor.initialMemory()
    local rollReversals = 0
    local lastRollDirection = 0
    local secondsToUprightOnAim: number? = nil
    for _ = 1, math.floor(INVERTED_RECOVERY_DEADLINE_SECONDS / Simulator.TIMESTEP + 0.5) do
        local inputs
        inputs, memory = MouseAimInstructor.compute(state, aim, CRUISE_THROTTLE, false, F16, memory)
        if math.abs(inputs.roll) >= ROLL_REVERSAL_STICK_THRESHOLD then
            local rollDirection = math.sign(inputs.roll)
            if lastRollDirection ~= 0 and rollDirection ~= lastRollDirection then
                rollReversals += 1
            end
            lastRollDirection = rollDirection
        end
        state = Simulator.step(state, inputs, F16, math.huge).state
        local upright = Quat.up(state.orientation).y > math.cos(UPRIGHT_BANK_TOLERANCE_RAD)
        local onAim = angleBetween(Quat.forward(state.orientation), aim) < TRACKING_TOLERANCE_RAD
        if secondsToUprightOnAim == nil and upright and onAim then
            secondsToUprightOnAim = state.simTime
        end
    end
    TestKit.expectTrue(secondsToUprightOnAim ~= nil, "upright with the nose within 5 degrees of aim by 6 s")
    TestKit.expectTrue(
        rollReversals <= MAXIMUM_ROLL_REVERSALS,
        string.format("at most one roll reversal (got %d)", rollReversals)
    )
end)

local DIVE_AIM_OFFSET_RAD = math.rad(15)
local DIVE_DEADLINE_SECONDS = 6
local SHALLOW_DIVE_OFFSET_RAD = math.rad(15)
local STEEP_DIVE_OFFSET_RAD = math.rad(30)
local INSIDE_EXIT_OFFSET_RAD = math.rad(5)
local ROLL_OVER_MINIMUM_ROLL_STICK = 0.5
local ROLL_OVER_DEADLINE_SECONDS = 10
local WINGS_LEVEL_TOLERANCE_RAD = math.rad(10)
local PUSH_BAND_INSIDE_CLOCK_RAD = math.rad(150)
local PULL_SIDE_CLOCK_RAD = math.rad(110)

local function aimAroundNose(offNoseRad: number, clockFromTopRad: number): Vec3.Vec3
    local acrossNose = Vec3.new(math.sin(clockFromTopRad), math.cos(clockFromTopRad), 0)
    return Vec3.add(Vec3.scale(acrossNose, math.sin(offNoseRad)), Vec3.new(0, 0, -math.cos(offNoseRad)))
end

TestKit.test("aim straight below the nose pushes without rolling", function()
    local inputs = computeAt(aimAboveNose(-DIVE_AIM_OFFSET_RAD))
    TestKit.expectTrue(inputs.pitch < 0, "pitch stick forward")
    TestKit.expectTrue(math.abs(inputs.roll) < NEUTRAL_STICK_TOLERANCE, "roll near neutral")
end)

TestKit.test("aim below and a little right pushes and rolls the belly toward it", function()
    local inputs = computeAt(aimAroundNose(DIVE_AIM_OFFSET_RAD, PUSH_BAND_INSIDE_CLOCK_RAD))
    TestKit.expectTrue(inputs.pitch < 0, "pitch stick forward")
    TestKit.expectTrue(inputs.roll < 0, "rolls left so the belly faces down and right")
end)

TestKit.test("aim more to the side than below still rolls toward it and pulls", function()
    local inputs = computeAt(aimAroundNose(DIVE_AIM_OFFSET_RAD, PULL_SIDE_CLOCK_RAD))
    TestKit.expectTrue(inputs.roll > 0, "rolls right so the canopy faces the aim")
end)

local JUST_INSIDE_PUSH_BAND_CLOCK_RAD = math.rad(180 - 35)
local JUST_OUTSIDE_PUSH_BAND_CLOCK_RAD = math.rad(180 - 45)

TestKit.test("the push band reaches 40 degrees either side of straight below the nose", function()
    local inside = computeAt(aimAroundNose(DIVE_AIM_OFFSET_RAD, JUST_INSIDE_PUSH_BAND_CLOCK_RAD))
    TestKit.expectTrue(inside.roll < 0, "35 degrees off straight down rolls the belly toward the aim")
    local outside = computeAt(aimAroundNose(DIVE_AIM_OFFSET_RAD, JUST_OUTSIDE_PUSH_BAND_CLOCK_RAD))
    TestKit.expectTrue(outside.roll > 0, "45 degrees off straight down rolls the canopy toward the aim")
end)

local function rollingOver(): MouseAimInstructor.Memory
    return { rollingOverForDive = true }
end

TestKit.test("aim 30 degrees below the nose starts rolling over instead of pushing", function()
    local inputs, memory = MouseAimInstructor.compute(
        cruiseState(),
        aimAboveNose(-STEEP_DIVE_OFFSET_RAD),
        CRUISE_THROTTLE,
        false,
        F16,
        MouseAimInstructor.initialMemory()
    )
    TestKit.expectTrue(memory.rollingOverForDive, "roll-over starts")
    TestKit.expectTrue(math.abs(inputs.roll) > ROLL_OVER_MINIMUM_ROLL_STICK, "rolls hard")
    TestKit.expectTrue(inputs.pitch > -NEUTRAL_STICK_TOLERANCE, "does not push")
end)

TestKit.test("aim 15 degrees below the nose pushes and stays out of roll-over", function()
    local inputs, memory = MouseAimInstructor.compute(
        cruiseState(),
        aimAboveNose(-SHALLOW_DIVE_OFFSET_RAD),
        CRUISE_THROTTLE,
        false,
        F16,
        MouseAimInstructor.initialMemory()
    )
    TestKit.expectTrue(not memory.rollingOverForDive, "no roll-over")
    TestKit.expectTrue(inputs.pitch < 0, "pitch stick forward")
    TestKit.expectTrue(math.abs(inputs.roll) < NEUTRAL_STICK_TOLERANCE, "roll near neutral")
end)

TestKit.test("roll-over keeps going until the aim is within 8 degrees of the nose", function()
    local held, heldMemory = MouseAimInstructor.compute(
        cruiseState(),
        aimAboveNose(-SHALLOW_DIVE_OFFSET_RAD),
        CRUISE_THROTTLE,
        false,
        F16,
        rollingOver()
    )
    TestKit.expectTrue(heldMemory.rollingOverForDive, "still rolling over at 15 degrees")
    TestKit.expectTrue(math.abs(held.roll) > ROLL_OVER_MINIMUM_ROLL_STICK, "still rolls hard at 15 degrees")
    local released, releasedMemory = MouseAimInstructor.compute(
        cruiseState(),
        aimAboveNose(-INSIDE_EXIT_OFFSET_RAD),
        CRUISE_THROTTLE,
        false,
        F16,
        rollingOver()
    )
    TestKit.expectTrue(not releasedMemory.rollingOverForDive, "roll-over ends at 5 degrees")
    TestKit.expectTrue(released.pitch < 0, "pushes again at 5 degrees")
end)

type DiveResult = { everInverted: boolean, secondsToTrack: number?, endsWingsLevelOnAim: boolean }

local function wingsLevelUpright(orientation: Quat.Quat): boolean
    return Quat.up(orientation).y > 0
        and math.abs(Quat.right(orientation).y) < math.sin(WINGS_LEVEL_TOLERANCE_RAD)
end

local function diveOnto(aim: Vec3.Vec3, seconds: number): DiveResult
    local state = cruiseState()
    local memory = MouseAimInstructor.initialMemory()
    local secondsToTrack: number? = nil
    local everInverted = false
    for _ = 1, math.floor(seconds / Simulator.TIMESTEP + 0.5) do
        local inputs
        inputs, memory = MouseAimInstructor.compute(state, aim, CRUISE_THROTTLE, false, F16, memory)
        state = Simulator.step(state, inputs, F16, math.huge).state
        everInverted = everInverted or Quat.up(state.orientation).y <= 0
        if
            secondsToTrack == nil
            and angleBetween(Quat.forward(state.orientation), aim) < TRACKING_TOLERANCE_RAD
        then
            secondsToTrack = state.simTime
        end
    end
    local onAim = angleBetween(Quat.forward(state.orientation), aim) < TRACKING_TOLERANCE_RAD
    return {
        everInverted = everInverted,
        secondsToTrack = secondsToTrack,
        endsWingsLevelOnAim = onAim and wingsLevelUpright(state.orientation),
    }
end

TestKit.test("closed loop dives onto an aim 15 degrees below level without rolling inverted", function()
    local result = diveOnto(aimAboveNose(-SHALLOW_DIVE_OFFSET_RAD), DIVE_DEADLINE_SECONDS)
    TestKit.expectTrue(not result.everInverted, "the canopy never points below the horizon")
    TestKit.expectTrue(
        result.secondsToTrack ~= nil,
        string.format(
            "nose within 5 degrees of aim by %g s (got %s)",
            DIVE_DEADLINE_SECONDS,
            tostring(result.secondsToTrack)
        )
    )
end)

TestKit.test("closed loop rolls over onto an aim 30 degrees below level and ends upright", function()
    local result = diveOnto(aimAboveNose(-STEEP_DIVE_OFFSET_RAD), ROLL_OVER_DEADLINE_SECONDS)
    TestKit.expectTrue(result.everInverted, "rolls inverted on the way down")
    TestKit.expectTrue(
        result.secondsToTrack ~= nil,
        string.format(
            "nose within 5 degrees of aim by %g s (got %s)",
            ROLL_OVER_DEADLINE_SECONDS,
            tostring(result.secondsToTrack)
        )
    )
    TestKit.expectTrue(result.endsWingsLevelOnAim, "ends wings level and on the aim")
end)

TestKit.test("throttle and airbrake pass through unchanged", function()
    local aim = aimRightOfNose(math.rad(45))
    local braking =
        MouseAimInstructor.compute(cruiseState(), aim, 0.37, true, F16, MouseAimInstructor.initialMemory())
    TestKit.expectEqual(braking.throttle, 0.37)
    TestKit.expectEqual(braking.airbrake, true)
    local notBraking =
        MouseAimInstructor.compute(cruiseState(), aim, 1, false, F16, MouseAimInstructor.initialMemory())
    TestKit.expectEqual(notBraking.throttle, 1)
    TestKit.expectEqual(notBraking.airbrake, false)
end)

TestKit.test("altered FBW limits rescale the instructor's pull and push", function()
    local altered = configWithLimits(alteredLimits())
    local pullAim = aimAboveNose(MAPPING_AIM_OFFSET_RAD)
    local pushAim = aimAboveNose(-MAPPING_AIM_OFFSET_RAD)
    local basePull = computeWith(pullAim, F16).pitch
    local basePush = computeWith(pushAim, F16).pitch
    TestKit.expectTrue(
        basePull > 0 and basePull < 0.5,
        string.format("unsaturated pull (got %.4f)", basePull)
    )
    TestKit.expectTrue(
        basePush < 0 and basePush > -0.5,
        string.format("unsaturated push (got %.4f)", basePush)
    )
    local pullScale = (F16.fbw.maxPositiveG - 1) / (ALTERED_MAX_POSITIVE_G - 1)
    local pushScale = (1 - F16.fbw.maxNegativeG) / (1 - ALTERED_MAX_NEGATIVE_G)
    TestKit.expectNear(computeWith(pullAim, altered).pitch, basePull * pullScale, MAPPING_TOLERANCE)
    TestKit.expectNear(computeWith(pushAim, altered).pitch, basePush * pushScale, MAPPING_TOLERANCE)
end)

TestKit.test("airbrake rescales the instructor's pull to the airbrake cap", function()
    local pullAim = aimAboveNose(MAPPING_AIM_OFFSET_RAD)
    local basePull = computeWith(pullAim, F16).pitch
    local pullScale = (F16.fbw.maxPositiveG - 1) / (F16.airbrakeFbw.maxPositiveG - 1)
    TestKit.expectNear(computeBraking(pullAim).pitch, basePull * pullScale, MAPPING_TOLERANCE)
end)

TestKit.test("altered roll-rate limit rescales the instructor's roll stick", function()
    local altered = configWithLimits(alteredLimits())
    local aim = aimRightOfNose(MAPPING_AIM_OFFSET_RAD)
    local baseRoll = computeWith(aim, F16).roll
    TestKit.expectTrue(
        baseRoll > 0 and baseRoll < 0.5,
        string.format("unsaturated roll (got %.4f)", baseRoll)
    )
    local rollScale = F16.fbw.maxRollRateRadPerSec / ALTERED_MAX_ROLL_RATE_RAD_PER_SEC
    TestKit.expectNear(computeWith(aim, altered).roll, baseRoll * rollScale, MAPPING_TOLERANCE)
end)
