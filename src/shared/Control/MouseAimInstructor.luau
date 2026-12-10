--!strict
local FlyByWire = require("../FlightModel/FlyByWire")
local Physics = require("../Physics")
local Quat = require("../Math/Quat")
local Types = require("../Types")
local Vec3 = require("../Math/Vec3")

local BODY_FORWARD = Vec3.new(0, 0, -1)
local BODY_UP = Vec3.new(0, 1, 0)
local WORLD_UP = Vec3.new(0, 1, 0)
local DIRECTLY_BEHIND_TOLERANCE = 1e-6

local AIM_ROLL_FULL_AUTHORITY_ANGLE_RAD = math.rad(8)
local PUSH_BAND_HALF_ANGLE_RAD = math.rad(40)
local DIVE_ROLL_OVER_ENTER_ANGLE_RAD = math.rad(20)
local DIVE_ROLL_OVER_EXIT_ANGLE_RAD = math.rad(8)
local ROLL_ANGLE_GAIN_PER_SEC = 2.5
local ROLL_RATE_DAMPING_GAIN = 1.0
local PITCH_ANGLE_GAIN_PER_SEC = 2.2
local PITCH_RATE_DAMPING_GAIN = 0.5
local YAW_ANGLE_GAIN_PER_RAD = 4
local MAX_YAW_STICK = 0.3

local MouseAimInstructor = {}

export type Memory = {
    rollingOverForDive: boolean,
}

function MouseAimInstructor.initialMemory(): Memory
    return { rollingOverForDive = false }
end

local function rollRate(state: Types.FlightState): number
    return -state.bodyRate.z
end

local function aimInBodyFrame(orientation: Quat.Quat, aimDirectionWorld: Vec3.Vec3): Vec3.Vec3
    local aimWorld = Vec3.normalize(aimDirectionWorld, Quat.forward(orientation))
    local aimBody = Quat.inverseRotate(orientation, aimWorld)
    if Vec3.length(Vec3.add(aimBody, BODY_FORWARD)) < DIRECTLY_BEHIND_TOLERANCE then
        return BODY_UP
    end
    return aimBody
end

local function directionAcrossNose(directionBody: Vec3.Vec3): Vec3.Vec3
    return Vec3.normalize(Vec3.new(directionBody.x, directionBody.y, 0), BODY_UP)
end

local function angleOffNose(aimBody: Vec3.Vec3): number
    return math.atan2(math.sqrt(aimBody.x * aimBody.x + aimBody.y * aimBody.y), -aimBody.z)
end

local function isMostlyBelowNose(aimAcrossNose: Vec3.Vec3): boolean
    local clockFromCanopyRad = math.atan2(aimAcrossNose.x, aimAcrossNose.y)
    return math.abs(clockFromCanopyRad) > math.pi - PUSH_BAND_HALF_ANGLE_RAD
end

local function nextRollingOverForDive(wasRollingOver: boolean, aimBody: Vec3.Vec3): boolean
    local offNoseRad = angleOffNose(aimBody)
    if wasRollingOver then
        return offNoseRad > DIVE_ROLL_OVER_EXIT_ANGLE_RAD
    end
    return offNoseRad > DIVE_ROLL_OVER_ENTER_ANGLE_RAD and isMostlyBelowNose(directionAcrossNose(aimBody))
end

local function canopyTargetAcrossNose(aimBody: Vec3.Vec3, rollingOverForDive: boolean): Vec3.Vec3
    local aimAcrossNose = directionAcrossNose(aimBody)
    if not rollingOverForDive and isMostlyBelowNose(aimAcrossNose) then
        return Vec3.scale(aimAcrossNose, -1)
    end
    return aimAcrossNose
end

local function rollReferenceAcrossNose(
    orientation: Quat.Quat,
    aimBody: Vec3.Vec3,
    rollingOverForDive: boolean
): Vec3.Vec3
    local aimAuthority = math.clamp(angleOffNose(aimBody) / AIM_ROLL_FULL_AUTHORITY_ANGLE_RAD, 0, 1)
    local worldUpBody = Quat.inverseRotate(orientation, WORLD_UP)
    return Vec3.add(
        Vec3.scale(canopyTargetAcrossNose(aimBody, rollingOverForDive), aimAuthority),
        Vec3.scale(directionAcrossNose(worldUpBody), 1 - aimAuthority)
    )
end

local function rollErrorRad(orientation: Quat.Quat, aimBody: Vec3.Vec3, rollingOverForDive: boolean): number
    local reference = rollReferenceAcrossNose(orientation, aimBody, rollingOverForDive)
    return math.atan2(reference.x, reference.y)
end

local function rollStick(state: Types.FlightState, rollError: number, limits: Types.FlyByWireLimits): number
    local commandedRollRate = ROLL_ANGLE_GAIN_PER_SEC * rollError - ROLL_RATE_DAMPING_GAIN * rollRate(state)
    return math.clamp(commandedRollRate / limits.maxRollRateRadPerSec, -1, 1)
end

local function pitchStick(
    state: Types.FlightState,
    aimBody: Vec3.Vec3,
    rollError: number,
    limits: Types.FlyByWireLimits
): number
    local pitchErrorRad = math.atan2(aimBody.y, -aimBody.z)
    local alignedWeight = math.max(math.cos(rollError), 0)
    local gravityHoldG = Quat.inverseRotate(state.orientation, WORLD_UP).y
    local loadFactorPerPitchRate = Vec3.length(state.velocity)
        / Physics.STANDARD_GRAVITY_METERS_PER_SECOND_SQUARED
    local commandedLoadFactorG = gravityHoldG
        + loadFactorPerPitchRate
            * (alignedWeight * PITCH_ANGLE_GAIN_PER_SEC * pitchErrorRad - PITCH_RATE_DAMPING_GAIN * state.bodyRate.x)
    return FlyByWire.stickForLoadFactorG(commandedLoadFactorG, limits)
end

local function yawStick(aimBody: Vec3.Vec3): number
    local sideErrorRad = math.atan2(aimBody.x, -aimBody.z)
    return math.clamp(YAW_ANGLE_GAIN_PER_RAD * sideErrorRad, -MAX_YAW_STICK, MAX_YAW_STICK)
end

function MouseAimInstructor.compute(
    state: Types.FlightState,
    aimDirectionWorld: Vec3.Vec3,
    throttle: number,
    airbrake: boolean,
    config: Types.AircraftConfig,
    memory: Memory
): (Types.StickInputs, Memory)
    local limits = FlyByWire.activeLimits(config, airbrake)
    local aimBody = aimInBodyFrame(state.orientation, aimDirectionWorld)
    local rollingOverForDive = nextRollingOverForDive(memory.rollingOverForDive, aimBody)
    local rollError = rollErrorRad(state.orientation, aimBody, rollingOverForDive)
    return {
        pitch = pitchStick(state, aimBody, rollError, limits),
        roll = rollStick(state, rollError, limits),
        yaw = yawStick(aimBody),
        throttle = throttle,
        airbrake = airbrake,
    }, { rollingOverForDive = rollingOverForDive }
end

return MouseAimInstructor
