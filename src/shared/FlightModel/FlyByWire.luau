--!strict
local Aerodynamics = require("./Aerodynamics")
local Physics = require("../Physics")
local Quat = require("../Math/Quat")
local Types = require("../Types")
local Vec3 = require("../Math/Vec3")

export type Telemetry = {
    aoaRad: number,
    betaRad: number,
    loadFactorG: number,
    airspeed: number,
}

local LEVEL_FLIGHT_LOAD_FACTOR_G = 1
local GRAVITY_WORLD = Vec3.new(0, -Physics.STANDARD_GRAVITY_METERS_PER_SECOND_SQUARED, 0)
local GAIN_REFERENCE_AIRSPEED_METERS_PER_SECOND = 250
local MINIMUM_GAIN_AIRSPEED_METERS_PER_SECOND = 60

local LOAD_FACTOR_INTEGRAL_GAIN_RAD_PER_SEC_PER_G = 0.2
local LOAD_FACTOR_PROPORTIONAL_AOA_RATE_GAIN = 3
local PITCH_RATE_DAMPING_GAIN_SECONDS = 1
local AOA_MARGIN_LOAD_FACTOR_PER_RAD = 25
local AOA_LIMIT_LOOKAHEAD_SECONDS = 0.3

local ROLL_RATE_ERROR_GAIN_SECONDS = 0.05

local MAX_SIDESLIP_COMMAND_RAD = math.rad(10)
local SIDESLIP_ERROR_GAIN = 0.6
local YAW_DAMPER_GAIN_SECONDS = 0.6

local FlyByWire = {}

local function gainAirspeed(airspeed: number): number
    return math.max(airspeed, MINIMUM_GAIN_AIRSPEED_METERS_PER_SECOND)
end

local function dynamicPressureGainScale(airspeed: number): number
    local airspeedRatio = GAIN_REFERENCE_AIRSPEED_METERS_PER_SECOND / gainAirspeed(airspeed)
    return airspeedRatio * airspeedRatio
end

local function actuate(
    current: number,
    target: number,
    maxDeflectionRad: number,
    maxChangeRad: number
): number
    local rateLimited = current + math.clamp(target - current, -maxChangeRad, maxChangeRad)
    return math.clamp(rateLimited, -maxDeflectionRad, maxDeflectionRad)
end

local function targetLoadFactorG(pitchStick: number, limits: Types.FlyByWireLimits): number
    if pitchStick >= 0 then
        return LEVEL_FLIGHT_LOAD_FACTOR_G + pitchStick * (limits.maxPositiveG - LEVEL_FLIGHT_LOAD_FACTOR_G)
    end
    return LEVEL_FLIGHT_LOAD_FACTOR_G + pitchStick * (LEVEL_FLIGHT_LOAD_FACTOR_G - limits.maxNegativeG)
end

function FlyByWire.activeLimits(config: Types.AircraftConfig, airbrake: boolean): Types.FlyByWireLimits
    return if airbrake then config.airbrakeFbw else config.fbw
end

function FlyByWire.stickForLoadFactorG(loadFactorG: number, limits: Types.FlyByWireLimits): number
    if loadFactorG >= LEVEL_FLIGHT_LOAD_FACTOR_G then
        return math.min(
            (loadFactorG - LEVEL_FLIGHT_LOAD_FACTOR_G) / (limits.maxPositiveG - LEVEL_FLIGHT_LOAD_FACTOR_G),
            1
        )
    end
    return math.max(
        (loadFactorG - LEVEL_FLIGHT_LOAD_FACTOR_G) / (LEVEL_FLIGHT_LOAD_FACTOR_G - limits.maxNegativeG),
        -1
    )
end

local function aoaLimitedErrorG(loadFactorErrorG: number, predictedAoaRad: number, maxAoaRad: number): number
    if loadFactorErrorG >= 0 then
        return math.min(loadFactorErrorG, (maxAoaRad - predictedAoaRad) * AOA_MARGIN_LOAD_FACTOR_PER_RAD)
    end
    return math.max(loadFactorErrorG, -(maxAoaRad + predictedAoaRad) * AOA_MARGIN_LOAD_FACTOR_PER_RAD)
end

local function aoaRate(
    state: Types.FlightState,
    aero: Aerodynamics.AeroResult,
    config: Types.AircraftConfig
): number
    local velocityNormal = Vec3.new(0, math.cos(aero.aoaRad), -math.sin(aero.aoaRad))
    local gravityBody = Quat.inverseRotate(state.orientation, GRAVITY_WORLD)
    local normalAcceleration = Vec3.dot(aero.forceBody, velocityNormal) / config.massKg
        + Vec3.dot(gravityBody, velocityNormal)
    return state.bodyRate.x - normalAcceleration / gainAirspeed(aero.airspeed)
end

local function pitchTarget(
    state: Types.FlightState,
    pitchStick: number,
    telemetry: Telemetry,
    config: Types.AircraftConfig,
    limits: Types.FlyByWireLimits,
    dt: number
): number
    local aero = Aerodynamics.compute(state, config)
    local currentAoaRate = aoaRate(state, aero, config)
    local predictedAoaRad = telemetry.aoaRad + currentAoaRate * AOA_LIMIT_LOOKAHEAD_SECONDS
    local loadFactorErrorG = targetLoadFactorG(pitchStick, limits) - telemetry.loadFactorG
    local limitedErrorG = aoaLimitedErrorG(loadFactorErrorG, predictedAoaRad, limits.maxAoaRad)
    local pitchAcceleration = aero.momentBody.x / config.inertia.yy
    local deflectionRate = dynamicPressureGainScale(telemetry.airspeed)
        * (
            LOAD_FACTOR_INTEGRAL_GAIN_RAD_PER_SEC_PER_G * limitedErrorG
            - LOAD_FACTOR_PROPORTIONAL_AOA_RATE_GAIN * currentAoaRate
            - PITCH_RATE_DAMPING_GAIN_SECONDS * pitchAcceleration
        )
    return state.surfaces.pitch + deflectionRate * dt
end

local function rollTarget(
    state: Types.FlightState,
    rollStick: number,
    telemetry: Telemetry,
    config: Types.AircraftConfig,
    limits: Types.FlyByWireLimits
): number
    local commandedRollRate = rollStick * limits.maxRollRateRadPerSec
    local rollRate = -state.bodyRate.z
    local spanRateScale = config.wingSpanM / (2 * gainAirspeed(telemetry.airspeed))
    local steadyRollDeflection = -config.rollDamping
        * spanRateScale
        * commandedRollRate
        / config.controlPower.roll
    local feedbackDeflection = dynamicPressureGainScale(telemetry.airspeed)
        * ROLL_RATE_ERROR_GAIN_SECONDS
        * (commandedRollRate - rollRate)
    return steadyRollDeflection + feedbackDeflection
end

local function yawTarget(
    state: Types.FlightState,
    yawStick: number,
    telemetry: Telemetry,
    config: Types.AircraftConfig
): number
    local commandedSideslipRad = -yawStick * MAX_SIDESLIP_COMMAND_RAD
    local yawRate = -state.bodyRate.y
    local steadySideslipDeflection = -config.yawStability * commandedSideslipRad / config.controlPower.yaw
    local feedbackDeflection = dynamicPressureGainScale(telemetry.airspeed)
        * (
            SIDESLIP_ERROR_GAIN * (telemetry.betaRad - commandedSideslipRad)
            - YAW_DAMPER_GAIN_SECONDS * yawRate
        )
    return steadySideslipDeflection + feedbackDeflection
end

function FlyByWire.commandSurfaces(
    state: Types.FlightState,
    inputs: Types.StickInputs,
    telemetry: Telemetry,
    config: Types.AircraftConfig,
    dt: number
): Types.ControlAxes
    local maxChangeRad = config.actuatorRateRadPerSec * dt
    local maxDeflection = config.maxDeflectionRad
    local surfaces = state.surfaces
    local limits = FlyByWire.activeLimits(config, inputs.airbrake)
    return {
        pitch = actuate(
            surfaces.pitch,
            pitchTarget(state, inputs.pitch, telemetry, config, limits, dt),
            maxDeflection.pitch,
            maxChangeRad
        ),
        roll = actuate(
            surfaces.roll,
            rollTarget(state, inputs.roll, telemetry, config, limits),
            maxDeflection.roll,
            maxChangeRad
        ),
        yaw = actuate(
            surfaces.yaw,
            yawTarget(state, inputs.yaw, telemetry, config),
            maxDeflection.yaw,
            maxChangeRad
        ),
    }
end

return FlyByWire
