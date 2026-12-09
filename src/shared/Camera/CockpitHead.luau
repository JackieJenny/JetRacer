--!strict
local CriticalDamping = require("../Control/CriticalDamping")
local Quat = require("../Math/Quat")
local Vec3 = require("../Math/Vec3")

local BODY_UP_AXIS = Vec3.new(0, 1, 0)
local BODY_RIGHT_AXIS = Vec3.new(1, 0, 0)
local NEAR_VERTICAL_YAW_FADE_HORIZONTAL_LENGTH = math.sin(math.rad(10))
local FOLLOW_ANGULAR_FREQUENCY_RAD_PER_SEC = 8

export type HeadAngles = { yawRadians: number, pitchRadians: number }

export type HeadTuning = {
    aimFraction: number,
    maxYawRadians: number,
    maxPitchDownRadians: number,
    maxPitchUpRadians: number,
}

export type HeadState = {
    angles: HeadAngles,
    yawRateRadiansPerSecond: number,
    pitchRateRadiansPerSecond: number,
}

local CockpitHead = {}

CockpitHead.TUNING = {
    aimFraction = 0.7,
    maxYawRadians = math.rad(100),
    maxPitchDownRadians = math.rad(30),
    maxPitchUpRadians = math.rad(70),
} :: HeadTuning

local function yawRadiansTowards(bodyDirection: Vec3.Vec3, horizontalLength: number): number
    local steeperThanWide = math.abs(bodyDirection.y) > horizontalLength
    local forwardComponent = if steeperThanWide then math.abs(bodyDirection.z) else -bodyDirection.z
    local nearVerticalFade = math.clamp(horizontalLength / NEAR_VERTICAL_YAW_FADE_HORIZONTAL_LENGTH, 0, 1)
    return math.atan2(-bodyDirection.x, forwardComponent) * nearVerticalFade
end

local function bodyAimAngles(jetOrientation: Quat.Quat, aimDirection: Vec3.Vec3): HeadAngles
    local bodyDirection = Quat.inverseRotate(jetOrientation, aimDirection)
    local horizontalLength = math.sqrt(bodyDirection.x * bodyDirection.x + bodyDirection.z * bodyDirection.z)
    return {
        yawRadians = yawRadiansTowards(bodyDirection, horizontalLength),
        pitchRadians = math.atan2(bodyDirection.y, horizontalLength),
    }
end

function CockpitHead.targetAngles(
    jetOrientation: Quat.Quat,
    aimDirection: Vec3.Vec3,
    tuning: HeadTuning
): HeadAngles
    local aimAngles = bodyAimAngles(jetOrientation, aimDirection)
    return {
        yawRadians = math.clamp(
            aimAngles.yawRadians * tuning.aimFraction,
            -tuning.maxYawRadians,
            tuning.maxYawRadians
        ),
        pitchRadians = math.clamp(
            aimAngles.pitchRadians * tuning.aimFraction,
            -tuning.maxPitchDownRadians,
            tuning.maxPitchUpRadians
        ),
    }
end

function CockpitHead.step(state: HeadState?, target: HeadAngles, frameSeconds: number): HeadState
    if state == nil then
        return { angles = target, yawRateRadiansPerSecond = 0, pitchRateRadiansPerSecond = 0 }
    end
    local angles, rates = CriticalDamping.step(
        Vec3.new(state.angles.yawRadians, state.angles.pitchRadians, 0),
        Vec3.new(state.yawRateRadiansPerSecond, state.pitchRateRadiansPerSecond, 0),
        Vec3.new(target.yawRadians, target.pitchRadians, 0),
        FOLLOW_ANGULAR_FREQUENCY_RAD_PER_SEC,
        math.max(frameSeconds, 0)
    )
    return {
        angles = { yawRadians = angles.x, pitchRadians = angles.y },
        yawRateRadiansPerSecond = rates.x,
        pitchRateRadiansPerSecond = rates.y,
    }
end

function CockpitHead.lookRotation(angles: HeadAngles): Quat.Quat
    return Quat.multiply(
        Quat.fromAxisAngle(BODY_UP_AXIS, angles.yawRadians),
        Quat.fromAxisAngle(BODY_RIGHT_AXIS, angles.pitchRadians)
    )
end

return CockpitHead
