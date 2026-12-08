--!strict
local Lookup = require("./Math/Lookup")
local Quat = require("./Math/Quat")
local Vec3 = require("./Math/Vec3")

export type Table1D = Lookup.Table1D
export type Table2D = Lookup.Table2D

export type ControlAxes = { pitch: number, roll: number, yaw: number }

export type StickInputs = {
    pitch: number,
    roll: number,
    yaw: number,
    throttle: number,
    airbrake: boolean,
    boost: boolean?,
}

export type AirframeState = {
    damage: number,
    destroyed: boolean,
}

export type AirframeLimits = {
    positiveDamageOnsetG: number,
    negativeDamageOnsetG: number,
    damagePerGPerSecond: number,
    fullProximityMeters: number,
    proximityRangeMeters: number,
    healPerSecond: number,
    boostDamagePerSecond: number,
}

export type InertiaKgM2 = { xx: number, yy: number, zz: number, xz: number }

export type FlyByWireLimits = {
    maxPositiveG: number,
    maxNegativeG: number,
    maxAoaRad: number,
    maxRollRateRadPerSec: number,
}

export type CollisionBox = {
    sizeM: Vec3.Vec3,
    centerOffsetM: Vec3.Vec3,
}

export type AircraftConfig = {
    id: string,
    massKg: number,
    wingAreaM2: number,
    wingSpanM: number,
    meanChordM: number,
    inertia: InertiaKgM2,
    liftCoefficient: Table2D,
    liftScale: number,
    sideForcePerBeta: number,
    zeroLiftDrag: Table1D,
    inducedDragFactor: number,
    highAlphaDragCoefficient: number,
    airbrakeDragCoefficient: number,
    pitchStability: number,
    yawStability: number,
    rollDamping: number,
    pitchDamping: number,
    yawDamping: number,
    controlPower: ControlAxes,
    maxDeflectionRad: ControlAxes,
    actuatorRateRadPerSec: number,
    militaryThrustN: Table1D,
    afterburnerThrustN: Table1D,
    boostThrustMultiplier: number,
    spoolTimeConstantSec: number,
    fbw: FlyByWireLimits,
    airbrakeFbw: FlyByWireLimits,
    airframe: AirframeLimits,
    collisionBox: CollisionBox,
    flightModelVersion: number,
}

export type FlightState = {
    position: Vec3.Vec3,
    orientation: Quat.Quat,
    velocity: Vec3.Vec3,
    bodyRate: Vec3.Vec3,
    surfaces: ControlAxes,
    engineSpool: number,
    airframe: AirframeState,
    simTime: number,
}

export type Telemetry = {
    aoaRad: number,
    betaRad: number,
    mach: number,
    loadFactorG: number,
    airspeed: number,
    proximityFactor: number,
}

export type StepResult = {
    state: FlightState,
    telemetry: Telemetry,
}

return {}
