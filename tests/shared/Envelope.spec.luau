--!strict
local TestKit = require("../TestKit")
local Vec3 = require("../../src/shared/Math/Vec3")
local Quat = require("../../src/shared/Math/Quat")
local Types = require("../../src/shared/Types")
local F16 = require("../../src/shared/Aircraft/F16")
local Simulator = require("../../src/shared/FlightModel/Simulator")

local SEA_LEVEL_POSITION = Vec3.new(0, 0, 0)
local GLIDE_START_POSITION = Vec3.new(0, 3000, 0)
local FULL_AFTERBURNER_THROTTLE = 1
local MILITARY_THROTTLE = 0.9
local IDLE_THROTTLE = 0

local ALTITUDE_HOLD_STICK_PER_METER = 0.002
local ALTITUDE_HOLD_STICK_PER_METER_PER_SECOND = 0.02

local TOP_SPEED_START_AIRSPEED = 250
local TOP_SPEED_SECONDS = 120
local TOP_SPEED_MIN_MACH = 1.05
local TOP_SPEED_MAX_MACH = 1.25

local MAX_TURN_START_AIRSPEED = 250
local MAX_TURN_SECONDS = 10
local MAX_TURN_END_AIRSPEED_LIMIT = 200
local FBW_PEAK_LOAD_FACTOR_TOLERANCE_G = 0.5
local FBW_PEAK_AOA_TOLERANCE_RAD = math.rad(1)

local AIRBRAKE_PULL_START_AIRSPEED = 300
local AIRBRAKE_CAP_TOLERANCE_G = 0.5
local AIRBRAKE_RELEASE_START_AIRSPEED = 350
local AIRBRAKE_RELEASE_SEARCH_SECONDS = 3
local AIRBRAKE_RELEASE_LOAD_FACTOR_G = 17.5
local AIRBRAKE_RELEASE_SETTLE_SECONDS = 1.5
local AIRBRAKE_RELEASE_WATCH_SECONDS = 1
local AIRBRAKE_RELEASE_MIN_HELD_G = 11

local GLIDE_START_AIRSPEED = 200
local GLIDE_SECONDS = 60

local SIDESLIP_RELEASE_BETA_RAD = math.rad(10)
local SIDESLIP_RELEASE_ALTITUDES_METERS = { 1000, 3000 }
local SIDESLIP_RELEASE_AIRSPEEDS = { 150, 250 }
local SIDESLIP_RELEASE_THROTTLE = 0.8
local SIDESLIP_RELEASE_SECONDS = 10
local SIDESLIP_SETTLE_DEADLINE_SECONDS = 5
local SIDESLIP_SETTLED_RAD = math.rad(2)

type FlightSummary = {
    finalState: Types.FlightState,
    finalTelemetry: Types.Telemetry,
    peakLoadFactorG: number,
    peakAoaRad: number,
    firstTimeAboveAoa: number?,
}

local function stepCountFor(seconds: number): number
    return math.floor(seconds / Simulator.TIMESTEP + 0.5)
end

local function altitudeHoldInputs(
    state: Types.FlightState,
    targetAltitudeMeters: number,
    throttle: number
): Types.StickInputs
    local altitudeErrorMeters = targetAltitudeMeters - state.position.y
    local pitchStick = ALTITUDE_HOLD_STICK_PER_METER * altitudeErrorMeters
        - ALTITUDE_HOLD_STICK_PER_METER_PER_SECOND * state.velocity.y
    return {
        pitch = math.clamp(pitchStick, -1, 1),
        roll = 0,
        yaw = 0,
        throttle = throttle,
        airbrake = false,
    }
end

local function fly(
    start: Types.FlightState,
    seconds: number,
    inputsFor: (Types.FlightState) -> Types.StickInputs,
    watchedAoaRad: number?
): FlightSummary
    local state = start
    local telemetry: Types.Telemetry? = nil
    local peakLoadFactorG = -math.huge
    local peakAoaRad = -math.huge
    local firstTimeAboveAoa: number? = nil
    for _ = 1, stepCountFor(seconds) do
        local result = Simulator.step(state, inputsFor(state), F16, math.huge)
        state = result.state
        telemetry = result.telemetry
        peakLoadFactorG = math.max(peakLoadFactorG, result.telemetry.loadFactorG)
        peakAoaRad = math.max(peakAoaRad, result.telemetry.aoaRad)
        if watchedAoaRad and firstTimeAboveAoa == nil and result.telemetry.aoaRad > watchedAoaRad then
            firstTimeAboveAoa = state.simTime
        end
    end
    assert(telemetry, "flew at least one step")
    return {
        finalState = state,
        finalTelemetry = telemetry,
        peakLoadFactorG = peakLoadFactorG,
        peakAoaRad = peakAoaRad,
        firstTimeAboveAoa = firstTimeAboveAoa,
    }
end

local function constantInputs(inputs: Types.StickInputs): (Types.FlightState) -> Types.StickInputs
    return function(_state: Types.FlightState): Types.StickInputs
        return inputs
    end
end

local function fullPull(throttle: number, airbrake: boolean): Types.StickInputs
    return { pitch = 1, roll = 0, yaw = 0, throttle = throttle, airbrake = airbrake }
end

local function seaLevelStart(airspeed: number): Types.FlightState
    return Simulator.initialState(SEA_LEVEL_POSITION, Quat.identity, airspeed)
end

local function expectFiniteVector(vector: Vec3.Vec3, label: string)
    TestKit.expectFinite(vector.x, label .. " x")
    TestKit.expectFinite(vector.y, label .. " y")
    TestKit.expectFinite(vector.z, label .. " z")
end

local function expectFiniteState(state: Types.FlightState)
    expectFiniteVector(state.position, "position")
    expectFiniteVector(state.velocity, "velocity")
    expectFiniteVector(state.bodyRate, "body rate")
    TestKit.expectFinite(state.orientation.w, "orientation w")
    expectFiniteVector(Vec3.new(state.orientation.x, state.orientation.y, state.orientation.z), "orientation")
end

TestKit.test("top_speed_sea_level", function()
    local summary = fly(seaLevelStart(TOP_SPEED_START_AIRSPEED), TOP_SPEED_SECONDS, function(state)
        return altitudeHoldInputs(state, SEA_LEVEL_POSITION.y, FULL_AFTERBURNER_THROTTLE)
    end)
    local mach = summary.finalTelemetry.mach
    TestKit.expectTrue(
        mach >= TOP_SPEED_MIN_MACH and mach <= TOP_SPEED_MAX_MACH,
        string.format("sea-level top speed Mach %.3f within [1.05, 1.25]", mach)
    )
    TestKit.expectTrue(
        math.abs(summary.finalState.position.y - SEA_LEVEL_POSITION.y) < 50,
        string.format("altitude held near sea level (%.1f m)", summary.finalState.position.y)
    )
end)

TestKit.test("overdriven throttle flies exactly like full afterburner", function()
    local overdrivenThrottle = 3
    local peakSpool = -math.huge
    local overdriven = fly(seaLevelStart(TOP_SPEED_START_AIRSPEED), TOP_SPEED_SECONDS, function(state)
        peakSpool = math.max(peakSpool, state.engineSpool)
        return altitudeHoldInputs(state, SEA_LEVEL_POSITION.y, overdrivenThrottle)
    end)
    local fullAfterburner = fly(seaLevelStart(TOP_SPEED_START_AIRSPEED), TOP_SPEED_SECONDS, function(state)
        return altitudeHoldInputs(state, SEA_LEVEL_POSITION.y, FULL_AFTERBURNER_THROTTLE)
    end)
    TestKit.expectTrue(
        math.max(peakSpool, overdriven.finalState.engineSpool) <= 1,
        string.format("engine spool never passes full (peak %.6f)", peakSpool)
    )
    local mach = overdriven.finalTelemetry.mach
    TestKit.expectTrue(
        mach <= TOP_SPEED_MAX_MACH,
        string.format("overdriven top speed Mach %.3f stays within 1.25", mach)
    )
    TestKit.expectEqual(mach, fullAfterburner.finalTelemetry.mach)
    TestKit.expectEqual(overdriven.finalState.position.z, fullAfterburner.finalState.position.z)
end)

TestKit.test("energy_bleed_in_max_turn", function()
    local summary = fly(
        seaLevelStart(MAX_TURN_START_AIRSPEED),
        MAX_TURN_SECONDS,
        constantInputs(fullPull(MILITARY_THROTTLE, false))
    )
    local airspeed = summary.finalTelemetry.airspeed
    TestKit.expectTrue(
        airspeed < MAX_TURN_END_AIRSPEED_LIMIT,
        string.format("airspeed after 10 s max pull %.1f m/s below 200", airspeed)
    )
end)

TestKit.test("fbw_caps_g", function()
    local summary = fly(
        seaLevelStart(MAX_TURN_START_AIRSPEED),
        MAX_TURN_SECONDS,
        constantInputs(fullPull(MILITARY_THROTTLE, false))
    )
    TestKit.expectTrue(
        summary.peakLoadFactorG <= F16.fbw.maxPositiveG + FBW_PEAK_LOAD_FACTOR_TOLERANCE_G,
        string.format("peak load factor %.2f g within the normal cap", summary.peakLoadFactorG)
    )
    TestKit.expectTrue(
        summary.peakLoadFactorG < F16.airframe.positiveDamageOnsetG,
        string.format("peak load factor %.2f g below the damage onset", summary.peakLoadFactorG)
    )
    TestKit.expectTrue(
        summary.peakAoaRad <= F16.fbw.maxAoaRad + FBW_PEAK_AOA_TOLERANCE_RAD,
        string.format("peak AoA %.2f deg within the normal cap", math.deg(summary.peakAoaRad))
    )
end)

TestKit.test("airbrake_exceeds_damage_onset", function()
    local summary = fly(
        seaLevelStart(AIRBRAKE_PULL_START_AIRSPEED),
        MAX_TURN_SECONDS,
        constantInputs(fullPull(MILITARY_THROTTLE, true))
    )
    TestKit.expectTrue(
        summary.peakLoadFactorG > F16.airframe.positiveDamageOnsetG,
        string.format("airbrake peak load factor %.2f g above the damage onset", summary.peakLoadFactorG)
    )
    TestKit.expectTrue(
        summary.peakLoadFactorG <= F16.airbrakeFbw.maxPositiveG + AIRBRAKE_CAP_TOLERANCE_G,
        string.format("airbrake peak load factor %.2f g within the airbrake cap", summary.peakLoadFactorG)
    )
end)

TestKit.test("airbrake_release_returns_to_normal_cap", function()
    local state = seaLevelStart(AIRBRAKE_RELEASE_START_AIRSPEED)
    local braking = fullPull(MILITARY_THROTTLE, true)
    local releaseLoadFactorG = -math.huge
    for _ = 1, stepCountFor(AIRBRAKE_RELEASE_SEARCH_SECONDS) do
        local result = Simulator.step(state, braking, F16, math.huge)
        state = result.state
        releaseLoadFactorG = result.telemetry.loadFactorG
        if releaseLoadFactorG >= AIRBRAKE_RELEASE_LOAD_FACTOR_G then
            break
        end
    end
    TestKit.expectTrue(
        releaseLoadFactorG >= AIRBRAKE_RELEASE_LOAD_FACTOR_G,
        string.format("reached %.2f g before release", releaseLoadFactorG)
    )
    local settling =
        fly(state, AIRBRAKE_RELEASE_SETTLE_SECONDS, constantInputs(fullPull(MILITARY_THROTTLE, false)))
    TestKit.expectTrue(
        settling.finalTelemetry.loadFactorG <= F16.fbw.maxPositiveG + AIRBRAKE_CAP_TOLERANCE_G,
        string.format("%.2f g 1.5 s after release", settling.finalTelemetry.loadFactorG)
    )
    local held = fly(
        settling.finalState,
        AIRBRAKE_RELEASE_WATCH_SECONDS,
        constantInputs(fullPull(MILITARY_THROTTLE, false))
    )
    local lowestLoadFactorG = math.huge
    local watched = settling.finalState
    for _ = 1, stepCountFor(AIRBRAKE_RELEASE_WATCH_SECONDS) do
        local result = Simulator.step(watched, fullPull(MILITARY_THROTTLE, false), F16, math.huge)
        watched = result.state
        lowestLoadFactorG = math.min(lowestLoadFactorG, result.telemetry.loadFactorG)
    end
    TestKit.expectTrue(
        held.peakLoadFactorG <= F16.fbw.maxPositiveG + AIRBRAKE_CAP_TOLERANCE_G,
        string.format("peak %.2f g after settling stays within the normal cap", held.peakLoadFactorG)
    )
    TestKit.expectTrue(
        lowestLoadFactorG >= AIRBRAKE_RELEASE_MIN_HELD_G,
        string.format("lowest %.2f g after settling shows no bobble", lowestLoadFactorG)
    )
end)

TestKit.test("glide_without_thrust", function()
    local start = Simulator.initialState(GLIDE_START_POSITION, Quat.identity, GLIDE_START_AIRSPEED)
    local summary = fly(
        start,
        GLIDE_SECONDS,
        constantInputs({ pitch = 0, roll = 0, yaw = 0, throttle = IDLE_THROTTLE, airbrake = false })
    )
    expectFiniteState(summary.finalState)
    TestKit.expectTrue(
        summary.finalState.position.y < GLIDE_START_POSITION.y,
        string.format("glide ends below its start (%.1f m)", summary.finalState.position.y)
    )
end)

local function sideslippingStart(altitudeMeters: number, airspeed: number): Types.FlightState
    local start = Simulator.initialState(Vec3.new(0, altitudeMeters, 0), Quat.identity, airspeed)
    start.velocity = Vec3.new(
        airspeed * math.sin(SIDESLIP_RELEASE_BETA_RAD),
        0,
        -airspeed * math.cos(SIDESLIP_RELEASE_BETA_RAD)
    )
    return start
end

local function secondsUntilSideslipStaysSettled(start: Types.FlightState): number?
    local neutral: Types.StickInputs =
        { pitch = 0, roll = 0, yaw = 0, throttle = SIDESLIP_RELEASE_THROTTLE, airbrake = false }
    local state = start
    local settledSince: number? = nil
    for _ = 1, stepCountFor(SIDESLIP_RELEASE_SECONDS) do
        local result = Simulator.step(state, neutral, F16, math.huge)
        state = result.state
        if math.abs(result.telemetry.betaRad) >= SIDESLIP_SETTLED_RAD then
            settledSince = nil
        elseif settledSince == nil then
            settledSince = state.simTime
        end
    end
    return settledSince
end

TestKit.test("fixed_stick_sideslip_damps", function()
    for _, altitudeMeters in SIDESLIP_RELEASE_ALTITUDES_METERS do
        for _, airspeed in SIDESLIP_RELEASE_AIRSPEEDS do
            local settledSince = secondsUntilSideslipStaysSettled(sideslippingStart(altitudeMeters, airspeed))
            TestKit.expectTrue(
                settledSince ~= nil and settledSince <= SIDESLIP_SETTLE_DEADLINE_SECONDS,
                string.format(
                    "beta stays under 2 degrees from 5 s at %d m, %d m/s (settled from %s)",
                    altitudeMeters,
                    airspeed,
                    tostring(settledSince)
                )
            )
        end
    end
end)
