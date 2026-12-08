--!strict
local AirframeDamage = require("./AirframeDamage")
local Aerodynamics = require("./Aerodynamics")
local Atmosphere = require("../Atmosphere")
local Engine = require("./Engine")
local FlyByWire = require("./FlyByWire")
local Physics = require("../Physics")
local Quat = require("../Math/Quat")
local Types = require("../Types")
local Vec3 = require("../Math/Vec3")

export type Stepper = { accumulatedSteps: number }

type AeroAxisVector = { roll: number, pitch: number, yaw: number }

local STEPS_PER_SECOND = 240
local GRAVITY_METERS_PER_SECOND_SQUARED = Physics.STANDARD_GRAVITY_METERS_PER_SECOND_SQUARED
local GRAVITY_WORLD = Vec3.new(0, -GRAVITY_METERS_PER_SECOND_SQUARED, 0)
local THRUST_DIRECTION_BODY = Vec3.new(0, 0, -1)
local SEA_LEVEL_DENSITY = Atmosphere.densityAt(0)
local INITIAL_ENGINE_SPOOL = 0.9

local Simulator = {}

Simulator.TIMESTEP = 1 / STEPS_PER_SECOND
Simulator.MAX_FRAME_SECONDS = 0.25

local function toAeroAxes(roblox: Vec3.Vec3): AeroAxisVector
    return { roll = -roblox.z, pitch = roblox.x, yaw = -roblox.y }
end

local function fromAeroAxes(aero: AeroAxisVector): Vec3.Vec3
    return Vec3.new(aero.pitch, -aero.yaw, -aero.roll)
end

function Simulator.angularAcceleration(
    bodyRate: Vec3.Vec3,
    momentBody: Vec3.Vec3,
    inertia: Types.InertiaKgM2
): Vec3.Vec3
    local rate = toAeroAxes(bodyRate)
    local moment = toAeroAxes(momentBody)
    local p, q, r = rate.roll, rate.pitch, rate.yaw
    local ixx, iyy, izz, ixz = inertia.xx, inertia.yy, inertia.zz, inertia.xz

    local rollEquationRhs = moment.roll + (iyy - izz) * q * r + ixz * p * q
    local pitchEquationRhs = moment.pitch + (izz - ixx) * p * r - ixz * (p * p - r * r)
    local yawEquationRhs = moment.yaw + (ixx - iyy) * p * q - ixz * q * r

    local determinant = ixx * izz - ixz * ixz
    return fromAeroAxes({
        roll = (izz * rollEquationRhs + ixz * yawEquationRhs) / determinant,
        pitch = pitchEquationRhs / iyy,
        yaw = (ixz * rollEquationRhs + ixx * yawEquationRhs) / determinant,
    })
end

function Simulator.advanceAttitude(
    orientation: Quat.Quat,
    bodyRate: Vec3.Vec3,
    momentBody: Vec3.Vec3,
    inertia: Types.InertiaKgM2,
    dt: number
): (Quat.Quat, Vec3.Vec3)
    local acceleration = Simulator.angularAcceleration(bodyRate, momentBody, inertia)
    local nextBodyRate = Vec3.add(bodyRate, Vec3.scale(acceleration, dt))
    return Quat.integrateBodyRate(orientation, nextBodyRate, dt), nextBodyRate
end

function Simulator.initialState(
    position: Vec3.Vec3,
    headingQuat: Quat.Quat,
    airspeed: number
): Types.FlightState
    return {
        position = position,
        orientation = headingQuat,
        velocity = Vec3.scale(Quat.forward(headingQuat), airspeed),
        bodyRate = Vec3.zero,
        surfaces = { pitch = 0, roll = 0, yaw = 0 },
        engineSpool = INITIAL_ENGINE_SPOOL,
        airframe = AirframeDamage.initial(),
        simTime = 0,
    }
end

local function finiteOr(value: number, fallback: number): number
    if typeof(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
        return fallback
    end
    return value
end

local function stickAxis(value: number): number
    return math.clamp(finiteOr(value, 0), -1, 1)
end

local function sanitizedInputs(state: Types.FlightState, inputs: Types.StickInputs): Types.StickInputs
    return {
        pitch = stickAxis(inputs.pitch),
        roll = stickAxis(inputs.roll),
        yaw = stickAxis(inputs.yaw),
        throttle = math.clamp(finiteOr(inputs.throttle, state.engineSpool), 0, 1),
        airbrake = inputs.airbrake == true,
        boost = inputs.boost == true,
    }
end

local function sanitizedProximityMeters(proximityMeters: number): number
    return math.max(finiteOr(proximityMeters, math.huge), 0)
end

function Simulator.step(
    state: Types.FlightState,
    inputs: Types.StickInputs,
    config: Types.AircraftConfig,
    proximityMeters: number
): Types.StepResult
    local dt = Simulator.TIMESTEP
    local appliedInputs = sanitizedInputs(state, inputs)
    local sanitizedProximity = sanitizedProximityMeters(proximityMeters)

    local aero = Aerodynamics.compute(state, config)
    local densityRatio = Atmosphere.densityAt(state.position.y) / SEA_LEVEL_DENSITY
    local boostThrustN = if appliedInputs.boost
        then Engine.boostThrust(aero.mach, densityRatio, config)
        else 0
    local thrustN = Engine.thrust(state.engineSpool, aero.mach, densityRatio, config) + boostThrustN
    local airframeForceBody = if appliedInputs.airbrake
        then Vec3.add(aero.forceBody, Aerodynamics.airbrakeForceBody(aero, config))
        else aero.forceBody
    local specificForceBody =
        Vec3.scale(Vec3.add(airframeForceBody, Vec3.scale(THRUST_DIRECTION_BODY, thrustN)), 1 / config.massKg)
    local loadFactorG = specificForceBody.y / GRAVITY_METERS_PER_SECOND_SQUARED

    local telemetry: Types.Telemetry = {
        aoaRad = aero.aoaRad,
        betaRad = aero.betaRad,
        mach = aero.mach,
        loadFactorG = loadFactorG,
        airspeed = aero.airspeed,
        proximityFactor = AirframeDamage.proximityFactor(sanitizedProximity, config.airframe),
    }

    local accelerationWorld = Vec3.add(Quat.rotate(state.orientation, specificForceBody), GRAVITY_WORLD)
    local velocity = Vec3.add(state.velocity, Vec3.scale(accelerationWorld, dt))
    local position = Vec3.add(state.position, Vec3.scale(velocity, dt))
    local orientation, bodyRate =
        Simulator.advanceAttitude(state.orientation, state.bodyRate, aero.momentBody, config.inertia, dt)

    return {
        state = {
            position = position,
            orientation = orientation,
            velocity = velocity,
            bodyRate = bodyRate,
            surfaces = FlyByWire.commandSurfaces(state, appliedInputs, telemetry, config, dt),
            engineSpool = Engine.advanceSpool(state.engineSpool, appliedInputs.throttle, config, dt),
            airframe = AirframeDamage.advance(
                state.airframe,
                loadFactorG,
                sanitizedProximity,
                config.airframe,
                dt,
                appliedInputs.boost
            ),
            simTime = state.simTime + dt,
        },
        telemetry = telemetry,
    }
end

function Simulator.newStepper(): Stepper
    return { accumulatedSteps = 0 }
end

function Simulator.advance(
    stepper: Stepper,
    state: Types.FlightState,
    frameSeconds: number,
    inputs: Types.StickInputs,
    config: Types.AircraftConfig,
    proximityMeters: number,
    onStep: (Types.StepResult) -> boolean
): (Types.FlightState, number)
    local clampedFrameSeconds = math.clamp(frameSeconds, 0, Simulator.MAX_FRAME_SECONDS)
    stepper.accumulatedSteps += clampedFrameSeconds * STEPS_PER_SECOND
    local current = state
    while stepper.accumulatedSteps >= 1 do
        stepper.accumulatedSteps -= 1
        local result = Simulator.step(current, inputs, config, proximityMeters)
        current = result.state
        if not onStep(result) then
            stepper.accumulatedSteps = 0
            break
        end
    end
    return current, stepper.accumulatedSteps
end

return Simulator
