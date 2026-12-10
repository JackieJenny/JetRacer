--!strict
local TestKit = require("../TestKit")
local Vec3 = require("../../src/shared/Math/Vec3")
local Quat = require("../../src/shared/Math/Quat")
local Types = require("../../src/shared/Types")
local F16 = require("../../src/shared/Aircraft/F16")
local Simulator = require("../../src/shared/FlightModel/Simulator")
local MouseAimInstructor = require("../../src/shared/Control/MouseAimInstructor")

local START_POSITION = Vec3.new(0, 1000, 0)
local WORLD_UP = Vec3.new(0, 1, 0)
local FULL_THROTTLE = 1
local SETTLE_THROTTLE = 0.8
local SETTLED_RAD = math.rad(2)
local MAXIMUM_NUDGE_OVERSHOOT_RAD = math.rad(2)
local NUDGE_OFFSET_RAD = math.rad(10)
local NUDGE_WATCH_SECONDS = 6
local SIDE_AIM_OFFSET_RAD = math.rad(60)
local SIDE_AIM_DEADLINE_SECONDS = 3.7
local CRUISE_AIRSPEED = 250
local SLOW_AIRSPEED = 150
local HALF_TURN_RAD = math.pi
local SLOW_HALF_TURN_DEADLINE_SECONDS = 8.0
local CRUISE_HALF_TURN_DEADLINE_SECONDS = 7.5
local HALF_TURN_WATCH_SECONDS = 12
local BRAKE_TURN_DEADLINE_SECONDS = 3.5
local BRAKE_TURN_TARGET_SPEED = 150
local BRAKE_WATCH_SECONDS = 10
local BRAKE_MINIMUM_SPEED = 75
local BRAKE_STRAIGHT_SECONDS = 4
local BRAKE_STRAIGHT_TARGET_SPEED = 185
local LOW_SPEED_PULL_AIRSPEED = 100
local LOW_SPEED_PULL_SECONDS = 5
local IDLE_THROTTLE = 0
local IDLE_PULL_SECONDS = 3
local AOA_CAP_TOLERANCE_RAD = math.rad(1)

type AimFor = (Types.FlightState) -> Vec3.Vec3

local function stepCountFor(seconds: number): number
    return math.floor(seconds / Simulator.TIMESTEP + 0.5)
end

local function startAt(airspeed: number): Types.FlightState
    return Simulator.initialState(START_POSITION, Quat.identity, airspeed)
end

local function angleBetween(a: Vec3.Vec3, b: Vec3.Vec3): number
    return math.atan2(Vec3.length(Vec3.cross(a, b)), Vec3.dot(a, b))
end

local function offsetFromAim(nose: Vec3.Vec3, aim: Vec3.Vec3): Vec3.Vec3
    return Vec3.sub(nose, Vec3.scale(aim, Vec3.dot(nose, aim)))
end

local function rotatedNose(axis: Vec3.Vec3, angleRad: number): Vec3.Vec3
    return Quat.rotate(Quat.fromAxisAngle(axis, angleRad), Quat.forward(Quat.identity))
end

local function headingOf(velocity: Vec3.Vec3): number
    return math.atan2(velocity.x, -velocity.z)
end

local function wrappedAngle(angleRad: number): number
    return (angleRad + math.pi) % (2 * math.pi) - math.pi
end

local function levelRightOfNose(state: Types.FlightState): Vec3.Vec3
    local forward = Quat.forward(state.orientation)
    local levelForward = Vec3.normalize(Vec3.new(forward.x, 0, forward.z), Vec3.new(0, 0, -1))
    return Vec3.cross(levelForward, WORLD_UP)
end

local function step(
    state: Types.FlightState,
    memory: MouseAimInstructor.Memory,
    aim: Vec3.Vec3,
    throttle: number,
    airbrake: boolean
): (Types.StepResult, MouseAimInstructor.Memory)
    local inputs, nextMemory = MouseAimInstructor.compute(state, aim, throttle, airbrake, F16, memory)
    return Simulator.step(state, inputs, F16, math.huge), nextMemory
end

local function secondsToSettle(aim: Vec3.Vec3, airspeed: number, watchSeconds: number): (number?, number)
    local state = startAt(airspeed)
    local memory = MouseAimInstructor.initialMemory()
    local initialOffset = offsetFromAim(Quat.forward(state.orientation), aim)
    local settledSince: number? = nil
    local worstOvershootRad = 0
    for stepIndex = 1, stepCountFor(watchSeconds) do
        local result
        result, memory = step(state, memory, aim, SETTLE_THROTTLE, false)
        state = result.state
        local nose = Quat.forward(state.orientation)
        local angleRad = angleBetween(nose, aim)
        if Vec3.dot(offsetFromAim(nose, aim), initialOffset) < 0 then
            worstOvershootRad = math.max(worstOvershootRad, angleRad)
        end
        if angleRad > SETTLED_RAD then
            settledSince = nil
        elseif settledSince == nil then
            settledSince = stepIndex * Simulator.TIMESTEP
        end
    end
    return settledSince, worstOvershootRad
end

local function secondsForHalfTurn(airspeed: number): number?
    local state = startAt(airspeed)
    local memory = MouseAimInstructor.initialMemory()
    local turnedRad = 0
    local previousHeading = headingOf(state.velocity)
    for stepIndex = 1, stepCountFor(HALF_TURN_WATCH_SECONDS) do
        local result
        result, memory = step(state, memory, levelRightOfNose(state), FULL_THROTTLE, false)
        state = result.state
        local heading = headingOf(state.velocity)
        turnedRad += math.abs(wrappedAngle(heading - previousHeading))
        previousHeading = heading
        if turnedRad >= HALF_TURN_RAD then
            return stepIndex * Simulator.TIMESTEP
        end
    end
    return nil
end

TestKit.test("nose reaches an aim 60 deg right within 3.7 s at 250 m/s", function()
    local settled = secondsToSettle(
        rotatedNose(WORLD_UP, -SIDE_AIM_OFFSET_RAD),
        CRUISE_AIRSPEED,
        2 * SIDE_AIM_DEADLINE_SECONDS
    )
    TestKit.expectTrue(
        settled ~= nil and settled <= SIDE_AIM_DEADLINE_SECONDS,
        string.format("settled within 2 deg at %s s", tostring(settled))
    )
end)

TestKit.test("a held 180 deg turn takes under 8.0 s at 150 m/s and under 7.5 s at 250 m/s", function()
    local slow = secondsForHalfTurn(SLOW_AIRSPEED)
    local cruise = secondsForHalfTurn(CRUISE_AIRSPEED)
    TestKit.expectTrue(
        slow ~= nil and slow < SLOW_HALF_TURN_DEADLINE_SECONDS,
        string.format("150 m/s half turn in %s s", tostring(slow))
    )
    TestKit.expectTrue(
        cruise ~= nil and cruise < CRUISE_HALF_TURN_DEADLINE_SECONDS,
        string.format("250 m/s half turn in %s s", tostring(cruise))
    )
end)

TestKit.test("small nudges overshoot at most 2 deg", function()
    for _, aim in
        { rotatedNose(Vec3.new(1, 0, 0), NUDGE_OFFSET_RAD), rotatedNose(WORLD_UP, -NUDGE_OFFSET_RAD) }
    do
        local _, overshootRad = secondsToSettle(aim, CRUISE_AIRSPEED, NUDGE_WATCH_SECONDS)
        TestKit.expectTrue(
            overshootRad <= MAXIMUM_NUDGE_OVERSHOOT_RAD,
            string.format("overshoot %.2f deg", math.deg(overshootRad))
        )
    end
end)

TestKit.test("airbrake alone at full burner takes 250 m/s below 185 m/s within 4 s", function()
    local state = startAt(CRUISE_AIRSPEED)
    local memory = MouseAimInstructor.initialMemory()
    local ahead = Quat.forward(state.orientation)
    local airspeed = CRUISE_AIRSPEED
    for _ = 1, stepCountFor(BRAKE_STRAIGHT_SECONDS) do
        local result
        result, memory = step(state, memory, ahead, FULL_THROTTLE, true)
        state = result.state
        airspeed = result.telemetry.airspeed
    end
    TestKit.expectTrue(
        airspeed < BRAKE_STRAIGHT_TARGET_SPEED,
        string.format("airspeed after 4 s of braking %.1f m/s", airspeed)
    )
end)

TestKit.test("airbrake in a hard turn reaches 150 m/s within 3.5 s and keeps flying", function()
    local state = startAt(CRUISE_AIRSPEED)
    local memory = MouseAimInstructor.initialMemory()
    local secondsToTarget: number? = nil
    local minimumAirspeed = math.huge
    local peakAoaRad = -math.huge
    for stepIndex = 1, stepCountFor(BRAKE_WATCH_SECONDS) do
        local result
        result, memory = step(state, memory, levelRightOfNose(state), FULL_THROTTLE, true)
        state = result.state
        minimumAirspeed = math.min(minimumAirspeed, result.telemetry.airspeed)
        peakAoaRad = math.max(peakAoaRad, result.telemetry.aoaRad)
        if secondsToTarget == nil and result.telemetry.airspeed <= BRAKE_TURN_TARGET_SPEED then
            secondsToTarget = stepIndex * Simulator.TIMESTEP
        end
    end
    TestKit.expectTrue(
        secondsToTarget ~= nil and secondsToTarget <= BRAKE_TURN_DEADLINE_SECONDS,
        string.format("reached 150 m/s at %s s", tostring(secondsToTarget))
    )
    TestKit.expectTrue(
        minimumAirspeed > BRAKE_MINIMUM_SPEED,
        string.format("minimum airspeed %.1f m/s stays above 75", minimumAirspeed)
    )
    TestKit.expectTrue(
        peakAoaRad <= F16.airbrakeFbw.maxAoaRad + AOA_CAP_TOLERANCE_RAD,
        string.format("peak AoA %.2f deg within the airbrake cap", math.deg(peakAoaRad))
    )
end)

TestKit.test("braked low-speed full pull stays controlled", function()
    local state = startAt(LOW_SPEED_PULL_AIRSPEED)
    local peakAoaRad = -math.huge
    local inputs: Types.StickInputs =
        { pitch = 1, roll = 0, yaw = 0, throttle = FULL_THROTTLE, airbrake = true }
    for _ = 1, stepCountFor(LOW_SPEED_PULL_SECONDS) do
        local result = Simulator.step(state, inputs, F16, math.huge)
        state = result.state
        peakAoaRad = math.max(peakAoaRad, result.telemetry.aoaRad)
    end
    TestKit.expectTrue(
        peakAoaRad <= F16.airbrakeFbw.maxAoaRad + AOA_CAP_TOLERANCE_RAD,
        string.format("peak AoA %.2f deg within the airbrake cap", math.deg(peakAoaRad))
    )
    TestKit.expectFinite(state.position.y, "altitude")
    TestKit.expectFinite(state.velocity.z, "velocity")
    TestKit.expectFinite(state.orientation.w, "orientation")
end)

TestKit.test("braked low-speed full pull at idle holds the airbrake AoA cap", function()
    local state = startAt(LOW_SPEED_PULL_AIRSPEED)
    local peakAoaRad = -math.huge
    local inputs: Types.StickInputs =
        { pitch = 1, roll = 0, yaw = 0, throttle = IDLE_THROTTLE, airbrake = true }
    for _ = 1, stepCountFor(IDLE_PULL_SECONDS) do
        local result = Simulator.step(state, inputs, F16, math.huge)
        state = result.state
        peakAoaRad = math.max(peakAoaRad, result.telemetry.aoaRad)
    end
    TestKit.expectTrue(
        peakAoaRad <= F16.airbrakeFbw.maxAoaRad + AOA_CAP_TOLERANCE_RAD,
        string.format("peak AoA %.2f deg within the airbrake cap at idle", math.deg(peakAoaRad))
    )
end)

TestKit.test("braked idle turns hold the airbrake AoA cap", function()
    for _, airspeed in { SLOW_AIRSPEED, CRUISE_AIRSPEED } do
        local state = startAt(airspeed)
        local memory = MouseAimInstructor.initialMemory()
        local peakAoaRad = -math.huge
        for _ = 1, stepCountFor(BRAKE_WATCH_SECONDS) do
            local result
            result, memory = step(state, memory, levelRightOfNose(state), IDLE_THROTTLE, true)
            state = result.state
            peakAoaRad = math.max(peakAoaRad, result.telemetry.aoaRad)
        end
        TestKit.expectTrue(
            peakAoaRad <= F16.airbrakeFbw.maxAoaRad + AOA_CAP_TOLERANCE_RAD,
            string.format("peak AoA %.2f deg within the cap from %d m/s", math.deg(peakAoaRad), airspeed)
        )
    end
end)
