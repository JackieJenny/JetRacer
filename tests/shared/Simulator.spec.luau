--!strict
local TestKit = require("../TestKit")
local Vec3 = require("../../src/shared/Math/Vec3")
local Quat = require("../../src/shared/Math/Quat")
local Types = require("../../src/shared/Types")
local F16 = require("../../src/shared/Aircraft/F16")
local Simulator = require("../../src/shared/FlightModel/Simulator")

local START_POSITION = Vec3.new(0, 1000, 0)
local CRUISE_AIRSPEED_METERS_PER_SECOND = 250
local DETERMINISM_SECONDS = 30
local LONG_SESSION_SECONDS = 600
local QUAT_NORM_TOLERANCE = 1e-9
local HITCH_FRAME_SECONDS = 2.0
local EXPECTED_HITCH_STEPS = 60
local COLLISION_STEP = 3
local WEAVE_PERIOD_SECONDS = 8
local WEAVE_ROLL_STICK = 0.3
local WEAVE_PITCH_STICK = 0.2
local CRUISE_THROTTLE = 0.8
local PITCH_MOMENT_NEWTON_METERS = 50000
local ROLL_MOMENT_NEWTON_METERS = 40000
local MOMENT_TEST_SECONDS = 1
local ANALYTIC_TOLERANCE = 1e-12
local PITCH_ANGLE_TOLERANCE_RAD = 0.01
local SANITIZE_SECONDS = 2
local AIRBRAKE_PULL_SECONDS = 3
local PULL_AIRSPEED_METERS_PER_SECOND = 300
local NEAR_TERRAIN_METERS = 5

local function stepCountFor(seconds: number): number
    return math.floor(seconds / Simulator.TIMESTEP + 0.5)
end

local function cruiseState(): Types.FlightState
    return Simulator.initialState(START_POSITION, Quat.identity, CRUISE_AIRSPEED_METERS_PER_SECOND)
end

local function weaveInputs(stepIndex: number): Types.StickInputs
    local phase = 2 * math.pi * stepIndex * Simulator.TIMESTEP / WEAVE_PERIOD_SECONDS
    return {
        pitch = WEAVE_PITCH_STICK * math.sin(2 * phase),
        roll = WEAVE_ROLL_STICK * math.sin(phase),
        yaw = 0,
        throttle = CRUISE_THROTTLE,
        airbrake = false,
    }
end

local function flyWeave(seconds: number): Types.FlightState
    local state = cruiseState()
    for stepIndex = 1, stepCountFor(seconds) do
        state = Simulator.step(state, weaveInputs(stepIndex), F16, math.huge).state
    end
    return state
end

local function quatNorm(q: Quat.Quat): number
    return math.sqrt(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z)
end

local function stick(pitch: number, throttle: number): Types.StickInputs
    return { pitch = pitch, roll = 0, yaw = 0, throttle = throttle, airbrake = false }
end

local function flyFor(
    state: Types.FlightState,
    inputs: Types.StickInputs,
    seconds: number,
    proximityMeters: number?
): Types.FlightState
    local current = state
    for _ = 1, stepCountFor(seconds) do
        current = Simulator.step(current, inputs, F16, proximityMeters or math.huge).state
    end
    return current
end

local function expectSameVector(actual: Vec3.Vec3, expected: Vec3.Vec3)
    TestKit.expectEqual(actual.x, expected.x)
    TestKit.expectEqual(actual.y, expected.y)
    TestKit.expectEqual(actual.z, expected.z)
end

local function expectSameState(actual: Types.FlightState, expected: Types.FlightState)
    expectSameVector(actual.position, expected.position)
    expectSameVector(actual.velocity, expected.velocity)
    expectSameVector(actual.bodyRate, expected.bodyRate)
    TestKit.expectEqual(actual.orientation.w, expected.orientation.w)
    TestKit.expectEqual(actual.orientation.x, expected.orientation.x)
    TestKit.expectEqual(actual.orientation.y, expected.orientation.y)
    TestKit.expectEqual(actual.orientation.z, expected.orientation.z)
    TestKit.expectEqual(actual.surfaces.pitch, expected.surfaces.pitch)
    TestKit.expectEqual(actual.surfaces.roll, expected.surfaces.roll)
    TestKit.expectEqual(actual.surfaces.yaw, expected.surfaces.yaw)
    TestKit.expectEqual(actual.engineSpool, expected.engineSpool)
end

local function expectFiniteState(state: Types.FlightState)
    for _, vector in { state.position, state.velocity, state.bodyRate } do
        TestKit.expectFinite(vector.x, "x")
        TestKit.expectFinite(vector.y, "y")
        TestKit.expectFinite(vector.z, "z")
    end
    TestKit.expectFinite(state.orientation.w, "orientation w")
    TestKit.expectFinite(state.orientation.x, "orientation x")
    TestKit.expectFinite(state.orientation.y, "orientation y")
    TestKit.expectFinite(state.orientation.z, "orientation z")
    TestKit.expectFinite(state.surfaces.pitch, "pitch surface")
    TestKit.expectFinite(state.surfaces.roll, "roll surface")
    TestKit.expectFinite(state.surfaces.yaw, "yaw surface")
    TestKit.expectFinite(state.engineSpool, "engine spool")
end

TestKit.test("deterministic", function()
    local first = flyWeave(DETERMINISM_SECONDS)
    local second = flyWeave(DETERMINISM_SECONDS)
    expectSameVector(first.position, second.position)
    expectSameVector(first.velocity, second.velocity)
    TestKit.expectEqual(first.orientation.w, second.orientation.w)
    TestKit.expectEqual(first.orientation.x, second.orientation.x)
    TestKit.expectEqual(first.orientation.y, second.orientation.y)
    TestKit.expectEqual(first.orientation.z, second.orientation.z)
    TestKit.expectTrue(
        Vec3.length(Vec3.sub(first.position, START_POSITION)) > 1000,
        "the scripted run actually flies"
    )
end)

TestKit.test("quat_norm_stable", function()
    local state = cruiseState()
    local worstNormError = 0
    for stepIndex = 1, stepCountFor(LONG_SESSION_SECONDS) do
        state = Simulator.step(state, weaveInputs(stepIndex), F16, math.huge).state
        worstNormError = math.max(worstNormError, math.abs(quatNorm(state.orientation) - 1))
    end
    TestKit.expectTrue(worstNormError <= QUAT_NORM_TOLERANCE, "quaternion norm within 1e-9 for 10 minutes")
    TestKit.expectFinite(state.position.y, "altitude after 10 minutes")
    TestKit.expectFinite(state.velocity.z, "velocity after 10 minutes")
end)

TestKit.test("frame_hitch_is_clamped", function()
    local stepper = Simulator.newStepper()
    local stepsRun = 0
    local finalState, alpha = Simulator.advance(
        stepper,
        cruiseState(),
        HITCH_FRAME_SECONDS,
        stick(0, CRUISE_THROTTLE),
        F16,
        math.huge,
        function(_result: Types.StepResult): boolean
            stepsRun += 1
            return true
        end
    )
    TestKit.expectEqual(stepsRun, EXPECTED_HITCH_STEPS)
    TestKit.expectNear(finalState.simTime, EXPECTED_HITCH_STEPS * Simulator.TIMESTEP, 1e-12)
    TestKit.expectTrue(alpha >= 0 and alpha < 1, "alpha remainder in [0, 1)")
end)

TestKit.test("stepper carries a partial step as the interpolation alpha", function()
    local stepper = Simulator.newStepper()
    local stepsRun = 0
    local function countStep(_result: Types.StepResult): boolean
        stepsRun += 1
        return true
    end
    local _, firstAlpha = Simulator.advance(
        stepper,
        cruiseState(),
        2.5 * Simulator.TIMESTEP,
        stick(0, 0.8),
        F16,
        math.huge,
        countStep
    )
    TestKit.expectEqual(stepsRun, 2)
    TestKit.expectNear(firstAlpha, 0.5, 1e-9)
    local _, secondAlpha = Simulator.advance(
        stepper,
        cruiseState(),
        0.5 * Simulator.TIMESTEP,
        stick(0, 0.8),
        F16,
        math.huge,
        countStep
    )
    TestKit.expectEqual(stepsRun, 3)
    TestKit.expectNear(secondAlpha, 0, 1e-9)
end)

TestKit.test("stop_on_collision", function()
    local stepper = Simulator.newStepper()
    local stepsRun = 0
    local lastReportedState: Types.FlightState? = nil
    local finalState = Simulator.advance(
        stepper,
        cruiseState(),
        Simulator.MAX_FRAME_SECONDS,
        stick(0, CRUISE_THROTTLE),
        F16,
        math.huge,
        function(result: Types.StepResult): boolean
            stepsRun += 1
            lastReportedState = result.state
            return stepsRun < COLLISION_STEP
        end
    )
    TestKit.expectEqual(stepsRun, COLLISION_STEP)
    TestKit.expectEqual(finalState, lastReportedState)
    TestKit.expectNear(finalState.simTime, COLLISION_STEP * Simulator.TIMESTEP, 1e-12)
end)

TestKit.test("constant pitch moment rotates the nose up", function()
    local orientation = Quat.identity
    local bodyRate = Vec3.zero
    local pitchMoment = Vec3.new(PITCH_MOMENT_NEWTON_METERS, 0, 0)
    for _ = 1, stepCountFor(MOMENT_TEST_SECONDS) do
        orientation, bodyRate =
            Simulator.advanceAttitude(orientation, bodyRate, pitchMoment, F16.inertia, Simulator.TIMESTEP)
    end
    local forward = Quat.forward(orientation)
    local expectedPitchRad = 0.5 * PITCH_MOMENT_NEWTON_METERS / F16.inertia.yy * MOMENT_TEST_SECONDS ^ 2
    TestKit.expectTrue(forward.y > 0, "forward vector points above the horizon")
    TestKit.expectNear(math.asin(forward.y), expectedPitchRad, PITCH_ANGLE_TOLERANCE_RAD)
    TestKit.expectNear(forward.x, 0, ANALYTIC_TOLERANCE)
    TestKit.expectTrue(bodyRate.x > 0, "pitch rate about +X is positive")
end)

TestKit.test("roll moment with Ixz couples into nose-right yaw", function()
    local rightWingDownMoment = Vec3.new(0, 0, -ROLL_MOMENT_NEWTON_METERS)
    local inertia = F16.inertia
    local acceleration = Simulator.angularAcceleration(Vec3.zero, rightWingDownMoment, inertia)
    local determinant = inertia.xx * inertia.zz - inertia.xz * inertia.xz
    local rollAcceleration = -acceleration.z
    local yawAcceleration = -acceleration.y
    TestKit.expectTrue(inertia.xz > 0, "F-16 Ixz is positive")
    TestKit.expectTrue(rollAcceleration > 0, "right-wing-down roll acceleration")
    TestKit.expectTrue(yawAcceleration > 0, "positive Ixz turns a right roll moment into nose-right yaw")
    TestKit.expectNear(
        rollAcceleration,
        inertia.zz * ROLL_MOMENT_NEWTON_METERS / determinant,
        ANALYTIC_TOLERANCE
    )
    TestKit.expectNear(
        yawAcceleration,
        inertia.xz * ROLL_MOMENT_NEWTON_METERS / determinant,
        ANALYTIC_TOLERANCE
    )
    TestKit.expectEqual(acceleration.x, 0)
end)

TestKit.test("gyroscopic coupling: roll and yaw rates produce pitch acceleration", function()
    local rollRate = 2
    local yawRate = 0.5
    local bodyRate = Vec3.new(0, -yawRate, -rollRate)
    local inertia = F16.inertia
    local acceleration = Simulator.angularAcceleration(bodyRate, Vec3.zero, inertia)
    local expectedPitchAcceleration = (
        (inertia.zz - inertia.xx) * rollRate * yawRate
        - inertia.xz * (rollRate * rollRate - yawRate * yawRate)
    ) / inertia.yy
    TestKit.expectNear(acceleration.x, expectedPitchAcceleration, ANALYTIC_TOLERANCE)
end)

TestKit.test("initialState flies along the heading at the given airspeed", function()
    local heading = Quat.fromAxisAngle(Vec3.new(0, 1, 0), math.rad(30))
    local state = Simulator.initialState(START_POSITION, heading, 200)
    local forward = Quat.forward(heading)
    TestKit.expectNear(state.velocity.x, forward.x * 200, 1e-12)
    TestKit.expectNear(state.velocity.z, forward.z * 200, 1e-12)
    TestKit.expectEqual(state.engineSpool, 0.9)
    TestKit.expectEqual(state.surfaces.pitch, 0)
    TestKit.expectEqual(state.airframe.damage, 0)
    TestKit.expectEqual(state.airframe.destroyed, false)
    TestKit.expectEqual(state.simTime, 0)
end)

TestKit.test("load factor reads 1 g in steady level flight", function()
    local state = flyFor(cruiseState(), stick(0, CRUISE_THROTTLE), 10)
    local result = Simulator.step(state, stick(0, CRUISE_THROTTLE), F16, math.huge)
    TestKit.expectNear(result.telemetry.loadFactorG, 1, 0.05)
end)

TestKit.test("out-of-range stick and throttle fly exactly like the range limits", function()
    local overdriven: Types.StickInputs = { pitch = 5, roll = -7, yaw = 2, throttle = 3, airbrake = true }
    local limits: Types.StickInputs = { pitch = 1, roll = -1, yaw = 1, throttle = 1, airbrake = true }
    expectSameState(
        flyFor(cruiseState(), overdriven, SANITIZE_SECONDS),
        flyFor(cruiseState(), limits, SANITIZE_SECONDS)
    )
    local underdriven: Types.StickInputs = { pitch = -4, roll = 9, yaw = -3, throttle = -2, airbrake = false }
    local lowerLimits: Types.StickInputs = { pitch = -1, roll = 1, yaw = -1, throttle = 0, airbrake = false }
    expectSameState(
        flyFor(cruiseState(), underdriven, SANITIZE_SECONDS),
        flyFor(cruiseState(), lowerLimits, SANITIZE_SECONDS)
    )
end)

TestKit.test("non-finite inputs fly exactly like neutral stick holding the current spool", function()
    local start = cruiseState()
    local neutral: Types.StickInputs =
        { pitch = 0, roll = 0, yaw = 0, throttle = start.engineSpool, airbrake = false }
    local expected = flyFor(start, neutral, SANITIZE_SECONDS)
    local nan = 0 / 0
    local nonFiniteInputs: { Types.StickInputs } = {
        { pitch = nan, roll = nan, yaw = nan, throttle = nan, airbrake = false },
        {
            pitch = math.huge,
            roll = -math.huge,
            yaw = math.huge,
            throttle = math.huge,
            airbrake = false,
        },
        {
            pitch = -math.huge,
            roll = math.huge,
            yaw = -math.huge,
            throttle = -math.huge,
            airbrake = false,
        },
    }
    for _, inputs in nonFiniteInputs do
        local flown = flyFor(start, inputs, SANITIZE_SECONDS)
        expectFiniteState(flown)
        expectSameState(flown, expected)
    end
end)

TestKit.test("a non-boolean airbrake counts as off", function()
    local base: Types.StickInputs = { pitch = 1, roll = 0, yaw = 0, throttle = 0.9, airbrake = false }
    local expected = flyFor(cruiseState(), base, SANITIZE_SECONDS)
    for _, notABoolean in { 1, "true", {} } do
        local inputs = table.clone(base)
        inputs.airbrake = notABoolean :: any
        expectSameState(flyFor(cruiseState(), inputs, SANITIZE_SECONDS), expected)
    end
end)

local function boostStick(): Types.StickInputs
    return { pitch = 0, roll = 0, yaw = 0, throttle = CRUISE_THROTTLE, airbrake = false, boost = true }
end

local function airbrakePull(): Types.StickInputs
    return { pitch = 1, roll = 0, yaw = 0, throttle = CRUISE_THROTTLE, airbrake = true }
end

local function pullState(): Types.FlightState
    return Simulator.initialState(START_POSITION, Quat.identity, PULL_AIRSPEED_METERS_PER_SECOND)
end

TestKit.test("an airbrake full pull with nothing nearby accumulates airframe damage", function()
    local pulled = flyFor(pullState(), airbrakePull(), AIRBRAKE_PULL_SECONDS, math.huge)
    TestKit.expectTrue(pulled.airframe.damage > 0, "damage after a sustained airbrake pull")
    TestKit.expectFinite(pulled.airframe.damage, "damage")
end)

TestKit.test("the same pull near terrain takes no damage and flies identically", function()
    local exposed = flyFor(pullState(), airbrakePull(), AIRBRAKE_PULL_SECONDS, math.huge)
    local protected = flyFor(pullState(), airbrakePull(), AIRBRAKE_PULL_SECONDS, NEAR_TERRAIN_METERS)
    TestKit.expectEqual(protected.airframe.damage, 0)
    expectSameState(protected, exposed)
end)

TestKit.test("invalid proximity is sanitised before it reaches the airframe", function()
    local start = pullState()
    local cases: { { invalid: number, sanitised: number } } = {
        { invalid = 0 / 0, sanitised = math.huge },
        { invalid = -20, sanitised = 0 },
        { invalid = -math.huge, sanitised = math.huge },
    }
    for _, case in cases do
        local invalidResult = Simulator.step(start, airbrakePull(), F16, case.invalid)
        local sanitisedResult = Simulator.step(start, airbrakePull(), F16, case.sanitised)
        TestKit.expectEqual(
            invalidResult.telemetry.proximityFactor,
            sanitisedResult.telemetry.proximityFactor
        )
        TestKit.expectEqual(invalidResult.state.airframe.damage, sanitisedResult.state.airframe.damage)
        TestKit.expectEqual(invalidResult.state.airframe.destroyed, sanitisedResult.state.airframe.destroyed)
        expectSameState(invalidResult.state, sanitisedResult.state)
    end
    local invalidFlown = flyFor(start, airbrakePull(), AIRBRAKE_PULL_SECONDS, 0 / 0)
    TestKit.expectFinite(invalidFlown.airframe.damage, "damage after NaN proximity")
    TestKit.expectTrue(invalidFlown.airframe.damage >= 0, "damage is never negative")
end)

TestKit.test("telemetry proximityFactor is 1 at 5 m and 0 with nothing nearby", function()
    local near = Simulator.step(cruiseState(), stick(0, CRUISE_THROTTLE), F16, NEAR_TERRAIN_METERS)
    local clear = Simulator.step(cruiseState(), stick(0, CRUISE_THROTTLE), F16, math.huge)
    TestKit.expectEqual(near.telemetry.proximityFactor, 1)
    TestKit.expectEqual(clear.telemetry.proximityFactor, 0)
end)

local BOOST_SECONDS = 3

TestKit.test("boost accelerates the jet harder than the same throttle without it", function()
    local withoutBoost = flyFor(cruiseState(), stick(0, CRUISE_THROTTLE), BOOST_SECONDS)
    local withBoost = flyFor(cruiseState(), boostStick(), BOOST_SECONDS)
    TestKit.expectTrue(
        Vec3.length(withBoost.velocity) > Vec3.length(withoutBoost.velocity) + 20,
        "boost adds at least 20 m/s over 3 s"
    )
end)

TestKit.test("boost with nothing nearby accumulates airframe damage at the boost rate", function()
    local boosted = flyFor(cruiseState(), boostStick(), 1, math.huge)
    TestKit.expectNear(boosted.airframe.damage, F16.airframe.boostDamagePerSecond, 1e-6)
end)

TestKit.test("the same boost near terrain takes no damage and flies identically", function()
    local exposed = flyFor(cruiseState(), boostStick(), BOOST_SECONDS, math.huge)
    local protected = flyFor(cruiseState(), boostStick(), BOOST_SECONDS, NEAR_TERRAIN_METERS)
    TestKit.expectEqual(protected.airframe.damage, 0)
    expectSameState(protected, exposed)
end)

TestKit.test("a non-boolean boost counts as off", function()
    local expected = flyFor(cruiseState(), stick(0, CRUISE_THROTTLE), SANITIZE_SECONDS)
    for _, notABoolean in { 1, "true", {} } do
        local inputs = stick(0, CRUISE_THROTTLE)
        inputs.boost = notABoolean :: any
        expectSameState(flyFor(cruiseState(), inputs, SANITIZE_SECONDS), expected)
    end
end)

TestKit.test("boost is deterministic", function()
    expectSameState(
        flyFor(cruiseState(), boostStick(), BOOST_SECONDS),
        flyFor(cruiseState(), boostStick(), BOOST_SECONDS)
    )
end)

local AIRBRAKE_SECONDS = 3
local AIRBRAKE_MIN_EXTRA_SLOWDOWN_METERS_PER_SECOND = 10

local function airbrakeStick(boost: boolean): Types.StickInputs
    return { pitch = 0, roll = 0, yaw = 0, throttle = CRUISE_THROTTLE, airbrake = true, boost = boost }
end

TestKit.test("airbrake slows the jet more than the same flight without it", function()
    local unbraked = flyFor(cruiseState(), stick(0, CRUISE_THROTTLE), AIRBRAKE_SECONDS)
    local braked = flyFor(cruiseState(), airbrakeStick(false), AIRBRAKE_SECONDS)
    TestKit.expectTrue(
        Vec3.length(braked.velocity)
            < Vec3.length(unbraked.velocity) - AIRBRAKE_MIN_EXTRA_SLOWDOWN_METERS_PER_SECOND,
        "airbrake removes at least 10 m/s more over 3 s"
    )
end)

TestKit.test("airbrake with boost is deterministic and both apply", function()
    local both = flyFor(cruiseState(), airbrakeStick(true), AIRBRAKE_SECONDS)
    expectSameState(both, flyFor(cruiseState(), airbrakeStick(true), AIRBRAKE_SECONDS))
    local brakeOnly = flyFor(cruiseState(), airbrakeStick(false), AIRBRAKE_SECONDS)
    local boostOnly = flyFor(cruiseState(), boostStick(), AIRBRAKE_SECONDS)
    TestKit.expectTrue(
        Vec3.length(both.velocity) > Vec3.length(brakeOnly.velocity),
        "boost still adds thrust"
    )
    TestKit.expectTrue(
        Vec3.length(both.velocity) < Vec3.length(boostOnly.velocity),
        "airbrake still adds drag"
    )
end)
