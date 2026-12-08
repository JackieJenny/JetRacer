--!strict
local TestKit = require("../TestKit")
local Vec3 = require("../../src/shared/Math/Vec3")
local Quat = require("../../src/shared/Math/Quat")
local Types = require("../../src/shared/Types")
local F16 = require("../../src/shared/Aircraft/F16")
local Aerodynamics = require("../../src/shared/FlightModel/Aerodynamics")
local FlyByWire = require("../../src/shared/FlightModel/FlyByWire")
local Physics = require("../../src/shared/Physics")

local STEP_SECONDS = 1 / 240
local CRUISE_AIRSPEED_METERS_PER_SECOND = 250
local LEVEL_FLIGHT_AOA_RAD = math.rad(2)
local SLOW_AIRSPEED_METERS_PER_SECOND = 120
local GRAVITY_WORLD = Vec3.new(0, -Physics.STANDARD_GRAVITY_METERS_PER_SECOND_SQUARED, 0)
local PITCH_AXIS = Vec3.new(1, 0, 0)
local TRIM_BISECTION_STEPS = 80
local MAX_DEFLECTION_CHANGE_RAD = F16.actuatorRateRadPerSec * STEP_SECONDS
local RATE_LIMIT_TOLERANCE_RAD = 1e-12

local function stateWith(surfaces: Types.ControlAxes, bodyRate: Vec3.Vec3): Types.FlightState
    return {
        position = Vec3.new(0, 1000, 0),
        orientation = Quat.identity,
        velocity = Vec3.new(0, 0, -CRUISE_AIRSPEED_METERS_PER_SECOND),
        bodyRate = bodyRate,
        surfaces = surfaces,
        engineSpool = 0.9,
        airframe = { damage = 0, destroyed = false },
        simTime = 0,
    }
end

local function stick(pitch: number, roll: number, yaw: number, airbrake: boolean): Types.StickInputs
    return { pitch = pitch, roll = roll, yaw = yaw, throttle = 0.9, airbrake = airbrake }
end

local function aoaState(
    aoaRad: number,
    airspeed: number,
    pitchRate: number,
    pitchDeflectionRad: number
): Types.FlightState
    return {
        position = Vec3.new(0, 1000, 0),
        orientation = Quat.fromAxisAngle(PITCH_AXIS, aoaRad),
        velocity = Vec3.new(0, 0, -airspeed),
        bodyRate = Vec3.new(pitchRate, 0, 0),
        surfaces = { pitch = pitchDeflectionRad, roll = 0, yaw = 0 },
        engineSpool = 0.9,
        airframe = { damage = 0, destroyed = false },
        simTime = 0,
    }
end

local function flightPathPitchRate(state: Types.FlightState): number
    local aero = Aerodynamics.compute(state, F16)
    local velocityNormal = Vec3.new(0, math.cos(aero.aoaRad), -math.sin(aero.aoaRad))
    local gravityBody = Quat.inverseRotate(state.orientation, GRAVITY_WORLD)
    local normalAcceleration = Vec3.dot(aero.forceBody, velocityNormal) / F16.massKg
        + Vec3.dot(gravityBody, velocityNormal)
    return normalAcceleration / aero.airspeed
end

local function pitchAccelerationAt(
    aoaRad: number,
    airspeed: number,
    pitchRate: number,
    deflectionRad: number
): number
    local aero = Aerodynamics.compute(aoaState(aoaRad, airspeed, pitchRate, deflectionRad), F16)
    return aero.momentBody.x / F16.inertia.yy
end

local function trimmedPitchState(aoaRad: number, airspeed: number): Types.FlightState
    local pitchRate = flightPathPitchRate(aoaState(aoaRad, airspeed, 0, 0))
    local low = -F16.maxDeflectionRad.pitch
    local high = F16.maxDeflectionRad.pitch
    for _ = 1, TRIM_BISECTION_STEPS do
        local middle = 0.5 * (low + high)
        if pitchAccelerationAt(aoaRad, airspeed, pitchRate, middle) > 0 then
            high = middle
        else
            low = middle
        end
    end
    return aoaState(aoaRad, airspeed, pitchRate, 0.5 * (low + high))
end

local function pitchCommand(
    state: Types.FlightState,
    pitchStick: number,
    airbrake: boolean,
    aoaRad: number,
    loadFactorG: number,
    airspeed: number
): number
    local flight = { aoaRad = aoaRad, betaRad = 0, loadFactorG = loadFactorG, airspeed = airspeed }
    return FlyByWire.commandSurfaces(state, stick(pitchStick, 0, 0, airbrake), flight, F16, STEP_SECONDS).pitch
end

local function telemetry(aoaRad: number, loadFactorG: number): FlyByWire.Telemetry
    return {
        aoaRad = aoaRad,
        betaRad = 0,
        loadFactorG = loadFactorG,
        airspeed = CRUISE_AIRSPEED_METERS_PER_SECOND,
    }
end

local function expectWithinActuatorRate(before: Types.ControlAxes, after: Types.ControlAxes)
    local limit = MAX_DEFLECTION_CHANGE_RAD + RATE_LIMIT_TOLERANCE_RAD
    TestKit.expectTrue(math.abs(after.pitch - before.pitch) <= limit, "pitch change within actuator rate")
    TestKit.expectTrue(math.abs(after.roll - before.roll) <= limit, "roll change within actuator rate")
    TestKit.expectTrue(math.abs(after.yaw - before.yaw) <= limit, "yaw change within actuator rate")
end

TestKit.test("trimmed pitch states have no pitch acceleration and no AoA rate", function()
    local cases = {
        { aoaRad = math.rad(10), airspeed = CRUISE_AIRSPEED_METERS_PER_SECOND },
        { aoaRad = math.rad(27), airspeed = SLOW_AIRSPEED_METERS_PER_SECOND },
        { aoaRad = math.rad(-6), airspeed = CRUISE_AIRSPEED_METERS_PER_SECOND },
        { aoaRad = LEVEL_FLIGHT_AOA_RAD, airspeed = CRUISE_AIRSPEED_METERS_PER_SECOND },
    }
    for _, case in cases do
        local state = trimmedPitchState(case.aoaRad, case.airspeed)
        local aero = Aerodynamics.compute(state, F16)
        TestKit.expectNear(aero.aoaRad, case.aoaRad, 1e-9)
        TestKit.expectNear(aero.momentBody.x / F16.inertia.yy, 0, 1e-9)
        TestKit.expectNear(state.bodyRate.x, flightPathPitchRate(state), 1e-12)
        TestKit.expectTrue(
            math.abs(state.surfaces.pitch) < F16.maxDeflectionRad.pitch,
            "trim inside deflection range"
        )
    end
end)

TestKit.test("G limiter backs off a full pull at 12.5 g", function()
    local state = trimmedPitchState(math.rad(10), CRUISE_AIRSPEED_METERS_PER_SECOND)
    local atLimit = pitchCommand(state, 1, false, math.rad(10), 12.5, CRUISE_AIRSPEED_METERS_PER_SECOND)
    local belowLimit = pitchCommand(state, 1, false, math.rad(10), 11, CRUISE_AIRSPEED_METERS_PER_SECOND)
    TestKit.expectTrue(atLimit < state.surfaces.pitch, "pitch command decreases at 12.5 g")
    TestKit.expectTrue(belowLimit > state.surfaces.pitch, "pitch command increases at 11 g")
end)

TestKit.test("AoA limiter reduces a full pull at 32 deg", function()
    local state = trimmedPitchState(math.rad(32), SLOW_AIRSPEED_METERS_PER_SECOND)
    local pastLimit = pitchCommand(state, 1, false, math.rad(32), 4, SLOW_AIRSPEED_METERS_PER_SECOND)
    local withinLimit = pitchCommand(state, 1, false, math.rad(25), 4, SLOW_AIRSPEED_METERS_PER_SECOND)
    TestKit.expectTrue(pastLimit < state.surfaces.pitch, "pitch command decreases at 32 deg")
    TestKit.expectTrue(withinLimit > state.surfaces.pitch, "pitch command increases at 25 deg")
end)

TestKit.test("activeLimits picks the airbrake set only while braking", function()
    TestKit.expectEqual(FlyByWire.activeLimits(F16, true), F16.airbrakeFbw)
    TestKit.expectEqual(FlyByWire.activeLimits(F16, false), F16.fbw)
end)

TestKit.test("airbrake keeps pulling a full pull at 14 g", function()
    local state = trimmedPitchState(math.rad(10), CRUISE_AIRSPEED_METERS_PER_SECOND)
    local braking = pitchCommand(state, 1, true, math.rad(10), 14, CRUISE_AIRSPEED_METERS_PER_SECOND)
    local normal = pitchCommand(state, 1, false, math.rad(10), 14, CRUISE_AIRSPEED_METERS_PER_SECOND)
    TestKit.expectTrue(braking > state.surfaces.pitch, "pitch command increases with the airbrake")
    TestKit.expectTrue(normal < state.surfaces.pitch, "pitch command decreases without the airbrake")
end)

TestKit.test("airbrake AoA limiter reduces a full pull at 37 deg", function()
    local state = trimmedPitchState(math.rad(37), SLOW_AIRSPEED_METERS_PER_SECOND)
    local command = pitchCommand(state, 1, true, math.rad(37), 4, SLOW_AIRSPEED_METERS_PER_SECOND)
    TestKit.expectTrue(command < state.surfaces.pitch, "pitch command decreases at 37 deg")
end)

TestKit.test("airbrake keeps pulling a full pull at 32 deg", function()
    local state = trimmedPitchState(math.rad(32), SLOW_AIRSPEED_METERS_PER_SECOND)
    local command = pitchCommand(state, 1, true, math.rad(32), 4, SLOW_AIRSPEED_METERS_PER_SECOND)
    TestKit.expectTrue(command > state.surfaces.pitch, "pitch command increases at 32 deg")
end)

TestKit.test("negative G limiter backs off a full push at -4.5 g", function()
    local state = trimmedPitchState(math.rad(-6), CRUISE_AIRSPEED_METERS_PER_SECOND)
    local pastLimit = pitchCommand(state, -1, false, math.rad(-6), -4.5, CRUISE_AIRSPEED_METERS_PER_SECOND)
    local withinLimit = pitchCommand(state, -1, false, math.rad(-6), -3.5, CRUISE_AIRSPEED_METERS_PER_SECOND)
    TestKit.expectTrue(pastLimit > state.surfaces.pitch, "pitch command increases at -4.5 g")
    TestKit.expectTrue(withinLimit < state.surfaces.pitch, "pitch command decreases at -3.5 g")
end)

TestKit.test("pull below the G target raises the pitch command", function()
    local state = trimmedPitchState(LEVEL_FLIGHT_AOA_RAD, CRUISE_AIRSPEED_METERS_PER_SECOND)
    local command = pitchCommand(state, 1, false, LEVEL_FLIGHT_AOA_RAD, 1, CRUISE_AIRSPEED_METERS_PER_SECOND)
    TestKit.expectTrue(command > state.surfaces.pitch, "pitch command increases")
end)

TestKit.test("deflection change per call stays within the actuator rate", function()
    local neutral = { pitch = 0, roll = 0, yaw = 0 }
    local fullDeflectionCases: { { inputs: Types.StickInputs, telemetry: FlyByWire.Telemetry } } = {
        { inputs = stick(1, 1, 1, false), telemetry = telemetry(LEVEL_FLIGHT_AOA_RAD, 1) },
        { inputs = stick(-1, -1, -1, false), telemetry = telemetry(LEVEL_FLIGHT_AOA_RAD, 1) },
        { inputs = stick(1, 1, 1, true), telemetry = telemetry(LEVEL_FLIGHT_AOA_RAD, 1) },
        { inputs = stick(-1, -1, -1, true), telemetry = telemetry(math.rad(40), 12) },
    }
    for _, case in fullDeflectionCases do
        local command = FlyByWire.commandSurfaces(
            stateWith(neutral, Vec3.zero),
            case.inputs,
            case.telemetry,
            F16,
            STEP_SECONDS
        )
        expectWithinActuatorRate(neutral, command)
    end
end)

TestKit.test("surface commands stay within maximum deflection", function()
    local saturated = {
        pitch = F16.maxDeflectionRad.pitch,
        roll = F16.maxDeflectionRad.roll,
        yaw = F16.maxDeflectionRad.yaw,
    }
    local command = FlyByWire.commandSurfaces(
        stateWith(saturated, Vec3.zero),
        stick(1, 1, 1, true),
        telemetry(LEVEL_FLIGHT_AOA_RAD, 1),
        F16,
        STEP_SECONDS
    )
    TestKit.expectTrue(command.pitch <= F16.maxDeflectionRad.pitch, "pitch within max deflection")
    TestKit.expectTrue(command.roll <= F16.maxDeflectionRad.roll, "roll within max deflection")
    TestKit.expectTrue(command.yaw <= F16.maxDeflectionRad.yaw, "yaw within max deflection")
end)

TestKit.test("neutral stick in level 1 g flight leaves roll and yaw centered", function()
    local command = FlyByWire.commandSurfaces(
        stateWith({ pitch = 0, roll = 0, yaw = 0 }, Vec3.zero),
        stick(0, 0, 0, false),
        telemetry(LEVEL_FLIGHT_AOA_RAD, 1),
        F16,
        STEP_SECONDS
    )
    TestKit.expectTrue(math.abs(command.roll) < 1e-6, "roll command near zero")
    TestKit.expectTrue(math.abs(command.yaw) < 1e-6, "yaw command near zero")
end)

TestKit.test("right roll stick commands right-wing-down aileron", function()
    local command = FlyByWire.commandSurfaces(
        stateWith({ pitch = 0, roll = 0, yaw = 0 }, Vec3.zero),
        stick(0, 1, 0, false),
        telemetry(LEVEL_FLIGHT_AOA_RAD, 1),
        F16,
        STEP_SECONDS
    )
    TestKit.expectTrue(command.roll > 0, "roll command positive")
end)

TestKit.test("roll channel backs off aileron when roll rate exceeds the command", function()
    local currentRollDeflectionRad = math.rad(17)
    local surfaces = { pitch = 0, roll = currentRollDeflectionRad, yaw = 0 }
    local rightRollAboveMaxRate = Vec3.new(0, 0, -(F16.fbw.maxRollRateRadPerSec + 2))
    local overspeed = FlyByWire.commandSurfaces(
        stateWith(surfaces, rightRollAboveMaxRate),
        stick(0, 1, 0, false),
        telemetry(LEVEL_FLIGHT_AOA_RAD, 1),
        F16,
        STEP_SECONDS
    )
    local starting = FlyByWire.commandSurfaces(
        stateWith(surfaces, Vec3.zero),
        stick(0, 1, 0, false),
        telemetry(LEVEL_FLIGHT_AOA_RAD, 1),
        F16,
        STEP_SECONDS
    )
    TestKit.expectTrue(overspeed.roll < currentRollDeflectionRad, "aileron reduced above commanded rate")
    TestKit.expectTrue(starting.roll > currentRollDeflectionRad, "aileron increased below commanded rate")
end)

TestKit.test("right rudder stick commands nose-right rudder", function()
    local command = FlyByWire.commandSurfaces(
        stateWith({ pitch = 0, roll = 0, yaw = 0 }, Vec3.zero),
        stick(0, 0, 1, false),
        telemetry(LEVEL_FLIGHT_AOA_RAD, 1),
        F16,
        STEP_SECONDS
    )
    TestKit.expectTrue(command.yaw > 0, "yaw command positive")
end)

TestKit.test("yaw damper opposes a nose-right yaw rate with neutral stick", function()
    local noseRightYawRate = Vec3.new(0, -0.5, 0)
    local command = FlyByWire.commandSurfaces(
        stateWith({ pitch = 0, roll = 0, yaw = 0 }, noseRightYawRate),
        stick(0, 0, 0, false),
        telemetry(LEVEL_FLIGHT_AOA_RAD, 1),
        F16,
        STEP_SECONDS
    )
    TestKit.expectTrue(command.yaw < 0, "yaw command negative")
end)

TestKit.test("roll and yaw commands are the same with or without airbrake", function()
    local state = stateWith({ pitch = 0.05, roll = 0.02, yaw = -0.01 }, Vec3.new(0.1, 0.2, -0.3))
    local flight = { aoaRad = math.rad(5), betaRad = math.rad(2), loadFactorG = 3, airspeed = 200 }
    local limited = FlyByWire.commandSurfaces(state, stick(0.4, 0.6, -0.3, false), flight, F16, STEP_SECONDS)
    local overridden =
        FlyByWire.commandSurfaces(state, stick(0.4, 0.6, -0.3, true), flight, F16, STEP_SECONDS)
    TestKit.expectEqual(overridden.roll, limited.roll)
    TestKit.expectEqual(overridden.yaw, limited.yaw)
end)

TestKit.test("commands stay finite at zero airspeed", function()
    local command = FlyByWire.commandSurfaces(
        stateWith({ pitch = 0, roll = 0, yaw = 0 }, Vec3.zero),
        stick(1, 1, 1, false),
        { aoaRad = 0, betaRad = 0, loadFactorG = 0, airspeed = 0 },
        F16,
        STEP_SECONDS
    )
    TestKit.expectFinite(command.pitch, "pitch")
    TestKit.expectFinite(command.roll, "roll")
    TestKit.expectFinite(command.yaw, "yaw")
end)

TestKit.test("stick for load factor maps the configured G limits to full stick", function()
    TestKit.expectEqual(FlyByWire.stickForLoadFactorG(F16.fbw.maxPositiveG, F16.fbw), 1)
    TestKit.expectEqual(FlyByWire.stickForLoadFactorG(F16.fbw.maxNegativeG, F16.fbw), -1)
    TestKit.expectEqual(FlyByWire.stickForLoadFactorG(1, F16.fbw), 0)
    TestKit.expectNear(FlyByWire.stickForLoadFactorG(6.5, F16.fbw), 0.5, 1e-12)
    TestKit.expectNear(FlyByWire.stickForLoadFactorG(-1.5, F16.fbw), -0.5, 1e-12)
    TestKit.expectEqual(FlyByWire.stickForLoadFactorG(13, F16.fbw), 1)
    TestKit.expectEqual(FlyByWire.stickForLoadFactorG(-6, F16.fbw), -1)
end)
