--!strict
local Quat = require("../Math/Quat")
local Vec3 = require("../Math/Vec3")

local LOCAL_UP_AXIS = Vec3.new(0, 1, 0)
local LOCAL_RIGHT_AXIS = Vec3.new(1, 0, 0)
local LOCAL_BACK_AXIS = Vec3.new(0, 0, 1)
local WORLD_UP = Vec3.new(0, 1, 0)

local RELEVEL_TIME_CONSTANT_SECONDS = 1
local RELEVEL_FULL_AUTHORITY_COS_PITCH = math.cos(math.rad(60))

local AimOrientation = {
    RELEVEL_TIME_CONSTANT_SECONDS = RELEVEL_TIME_CONSTANT_SECONDS,
}

function AimOrientation.fromDirection(direction: Vec3.Vec3): Quat.Quat
    local horizontalLength = math.sqrt(direction.x * direction.x + direction.z * direction.z)
    local yawRad = math.atan2(-direction.x, -direction.z)
    local pitchRad = math.atan2(direction.y, horizontalLength)
    return Quat.multiply(
        Quat.fromAxisAngle(LOCAL_UP_AXIS, yawRad),
        Quat.fromAxisAngle(LOCAL_RIGHT_AXIS, pitchRad)
    )
end

function AimOrientation.direction(aim: Quat.Quat): Vec3.Vec3
    return Quat.forward(aim)
end

function AimOrientation.rotateByMouse(
    aim: Quat.Quat,
    deltaRightPixels: number,
    deltaDownPixels: number,
    radiansPerPixel: number
): Quat.Quat
    local yawAboutLocalUp = Quat.fromAxisAngle(LOCAL_UP_AXIS, -deltaRightPixels * radiansPerPixel)
    local pitchAboutLocalRight = Quat.fromAxisAngle(LOCAL_RIGHT_AXIS, -deltaDownPixels * radiansPerPixel)
    return Quat.normalize(Quat.multiply(Quat.multiply(aim, yawAboutLocalUp), pitchAboutLocalRight))
end

function AimOrientation.rotateByMouseInView(
    aim: Quat.Quat,
    deltaRightPixels: number,
    deltaDownPixels: number,
    radiansPerPixel: number,
    viewUp: Vec3.Vec3
): Quat.Quat
    local viewUpLocal = Quat.inverseRotate(aim, viewUp)
    local viewRollRadians = math.atan2(-viewUpLocal.x, viewUpLocal.y)
    local cosRoll = math.cos(viewRollRadians)
    local sinRoll = math.sin(viewRollRadians)
    return AimOrientation.rotateByMouse(
        aim,
        deltaRightPixels * cosRoll + deltaDownPixels * sinRoll,
        deltaDownPixels * cosRoll - deltaRightPixels * sinRoll,
        radiansPerPixel
    )
end

local function relevelAuthority(worldUpAcrossAimLength: number): number
    local linearAuthority = math.clamp(worldUpAcrossAimLength / RELEVEL_FULL_AUTHORITY_COS_PITCH, 0, 1)
    return linearAuthority * linearAuthority
end

function AimOrientation.relevel(aim: Quat.Quat, frameSeconds: number): Quat.Quat
    local worldUpLocal = Quat.inverseRotate(aim, WORLD_UP)
    local worldUpAcrossAimLength =
        math.sqrt(worldUpLocal.x * worldUpLocal.x + worldUpLocal.y * worldUpLocal.y)
    local rollErrorRad = math.atan2(worldUpLocal.x, worldUpLocal.y)
    local convergedFraction = 1 - math.exp(-frameSeconds / RELEVEL_TIME_CONSTANT_SECONDS)
    local correctionRad = rollErrorRad * convergedFraction * relevelAuthority(worldUpAcrossAimLength)
    return Quat.normalize(Quat.multiply(aim, Quat.fromAxisAngle(LOCAL_BACK_AXIS, -correctionRad)))
end

return AimOrientation
