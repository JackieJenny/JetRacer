--!strict
local Atmosphere = require("../Atmosphere")
local Lookup = require("../Math/Lookup")
local Quat = require("../Math/Quat")
local Types = require("../Types")
local Vec3 = require("../Math/Vec3")

export type AeroResult = {
    forceBody: Vec3.Vec3,
    momentBody: Vec3.Vec3,
    aoaRad: number,
    betaRad: number,
    mach: number,
    dynamicPressure: number,
    airspeed: number,
}

type FlowAngles = { aoaRad: number, betaRad: number }
type AeroAxisRates = { roll: number, pitch: number, yaw: number }

local MINIMUM_FLOW_ANGLE_AIRSPEED_METERS_PER_SECOND = 1
local MINIMUM_DAMPING_AIRSPEED_METERS_PER_SECOND = 1
local BODY_RIGHT = Vec3.new(1, 0, 0)

local Aerodynamics = {}

local function flowAnglesFrom(bodyVelocity: Vec3.Vec3, airspeed: number): FlowAngles
    if not (airspeed >= MINIMUM_FLOW_ANGLE_AIRSPEED_METERS_PER_SECOND) then
        return { aoaRad = 0, betaRad = 0 }
    end
    local forwardSpeed = -bodyVelocity.z
    local downwardSpeed = -bodyVelocity.y
    local rightwardSpeed = bodyVelocity.x
    return {
        aoaRad = math.atan2(downwardSpeed, forwardSpeed),
        betaRad = math.asin(math.clamp(rightwardSpeed / airspeed, -1, 1)),
    }
end

local function aeroAxisRatesFrom(bodyRate: Vec3.Vec3): AeroAxisRates
    return { roll = -bodyRate.z, pitch = bodyRate.x, yaw = -bodyRate.y }
end

local function liftDirectionFor(aoaRad: number): Vec3.Vec3
    return Vec3.new(0, math.cos(aoaRad), -math.sin(aoaRad))
end

local function dragCoefficientFor(
    config: Types.AircraftConfig,
    liftCoefficient: number,
    aoaRad: number,
    mach: number
): number
    local sinAoa = math.sin(aoaRad)
    return Lookup.sample1D(config.zeroLiftDrag, mach)
        + config.inducedDragFactor * liftCoefficient * liftCoefficient
        + config.highAlphaDragCoefficient * sinAoa * sinAoa
end

local function forceBodyFor(
    config: Types.AircraftConfig,
    bodyVelocity: Vec3.Vec3,
    flowAngles: FlowAngles,
    mach: number,
    dynamicPressureTimesArea: number
): Vec3.Vec3
    local tableLiftCoefficient = Lookup.sample2D(config.liftCoefficient, flowAngles.aoaRad, mach)
    local liftCoefficient = tableLiftCoefficient * config.liftScale
    local dragCoefficient = dragCoefficientFor(config, tableLiftCoefficient, flowAngles.aoaRad, mach)
    local sideForceCoefficient = config.sideForcePerBeta * flowAngles.betaRad
    local dragDirection = Vec3.scale(Vec3.normalize(bodyVelocity, Vec3.zero), -1)
    local coefficientVector = Vec3.add(
        Vec3.add(
            Vec3.scale(liftDirectionFor(flowAngles.aoaRad), liftCoefficient),
            Vec3.scale(dragDirection, dragCoefficient)
        ),
        Vec3.scale(BODY_RIGHT, sideForceCoefficient)
    )
    return Vec3.scale(coefficientVector, dynamicPressureTimesArea)
end

local function momentBodyFor(
    state: Types.FlightState,
    config: Types.AircraftConfig,
    flowAngles: FlowAngles,
    airspeed: number,
    dynamicPressureTimesArea: number
): Vec3.Vec3
    local rates = aeroAxisRatesFrom(state.bodyRate)
    local surfaces = state.surfaces
    local dampingAirspeed = math.max(airspeed, MINIMUM_DAMPING_AIRSPEED_METERS_PER_SECOND)
    local spanRateScale = config.wingSpanM / (2 * dampingAirspeed)
    local chordRateScale = config.meanChordM / (2 * dampingAirspeed)

    local rollCoefficient = config.controlPower.roll * surfaces.roll
        + config.rollDamping * rates.roll * spanRateScale
    local pitchCoefficient = config.pitchStability * math.sin(flowAngles.aoaRad)
        + config.controlPower.pitch * surfaces.pitch
        + config.pitchDamping * rates.pitch * chordRateScale
    local yawCoefficient = config.yawStability * flowAngles.betaRad
        + config.controlPower.yaw * surfaces.yaw
        + config.yawDamping * rates.yaw * spanRateScale

    local rollMoment = dynamicPressureTimesArea * config.wingSpanM * rollCoefficient
    local pitchMoment = dynamicPressureTimesArea * config.meanChordM * pitchCoefficient
    local yawMoment = dynamicPressureTimesArea * config.wingSpanM * yawCoefficient
    return Vec3.new(pitchMoment, -yawMoment, -rollMoment)
end

local function airflowDirectionBody(aoaRad: number, betaRad: number): Vec3.Vec3
    local cosBeta = math.cos(betaRad)
    return Vec3.new(math.sin(betaRad), -math.sin(aoaRad) * cosBeta, -math.cos(aoaRad) * cosBeta)
end

function Aerodynamics.airbrakeForceBody(aero: AeroResult, config: Types.AircraftConfig): Vec3.Vec3
    if not (aero.airspeed >= MINIMUM_FLOW_ANGLE_AIRSPEED_METERS_PER_SECOND) then
        return Vec3.zero
    end
    local dragNewtons = config.airbrakeDragCoefficient * aero.dynamicPressure * config.wingAreaM2
    return Vec3.scale(airflowDirectionBody(aero.aoaRad, aero.betaRad), -dragNewtons)
end

function Aerodynamics.compute(state: Types.FlightState, config: Types.AircraftConfig): AeroResult
    local altitudeMeters = state.position.y
    local bodyVelocity = Quat.inverseRotate(state.orientation, state.velocity)
    local airspeed = Vec3.length(bodyVelocity)
    local mach = airspeed / Atmosphere.speedOfSoundAt(altitudeMeters)
    local dynamicPressure = 0.5 * Atmosphere.densityAt(altitudeMeters) * airspeed * airspeed
    local dynamicPressureTimesArea = dynamicPressure * config.wingAreaM2
    local flowAngles = flowAnglesFrom(bodyVelocity, airspeed)

    return {
        forceBody = forceBodyFor(config, bodyVelocity, flowAngles, mach, dynamicPressureTimesArea),
        momentBody = momentBodyFor(state, config, flowAngles, airspeed, dynamicPressureTimesArea),
        aoaRad = flowAngles.aoaRad,
        betaRad = flowAngles.betaRad,
        mach = mach,
        dynamicPressure = dynamicPressure,
        airspeed = airspeed,
    }
end

return Aerodynamics
