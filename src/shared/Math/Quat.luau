--!strict
local Vec3 = require("./Vec3")

export type Quat = { w: number, x: number, y: number, z: number }

local MINIMUM_ROTATION_ANGLE_RADIANS = 1e-12

local Quat = {}

Quat.identity = { w = 1, x = 0, y = 0, z = 0 } :: Quat

function Quat.multiply(a: Quat, b: Quat): Quat
    return {
        w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
        x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
        z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
    }
end

function Quat.conjugate(q: Quat): Quat
    return { w = q.w, x = -q.x, y = -q.y, z = -q.z }
end

function Quat.normalize(q: Quat): Quat
    local norm = math.sqrt(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z)
    return { w = q.w / norm, x = q.x / norm, y = q.y / norm, z = q.z / norm }
end

function Quat.fromAxisAngle(axis: Vec3.Vec3, angleRadians: number): Quat
    local unitAxis = Vec3.normalize(axis, Vec3.zero)
    local halfAngleRadians = angleRadians / 2
    local sine = math.sin(halfAngleRadians)
    return {
        w = math.cos(halfAngleRadians),
        x = unitAxis.x * sine,
        y = unitAxis.y * sine,
        z = unitAxis.z * sine,
    }
end

function Quat.rotate(q: Quat, v: Vec3.Vec3): Vec3.Vec3
    local vectorPart = Vec3.new(q.x, q.y, q.z)
    local twiceCross = Vec3.scale(Vec3.cross(vectorPart, v), 2)
    return Vec3.add(Vec3.add(v, Vec3.scale(twiceCross, q.w)), Vec3.cross(vectorPart, twiceCross))
end

function Quat.inverseRotate(q: Quat, v: Vec3.Vec3): Vec3.Vec3
    return Quat.rotate(Quat.conjugate(q), v)
end

function Quat.integrateBodyRate(q: Quat, bodyRateRadiansPerSecond: Vec3.Vec3, timeStepSeconds: number): Quat
    local rotationAngleRadians = Vec3.length(bodyRateRadiansPerSecond) * timeStepSeconds
    if rotationAngleRadians < MINIMUM_ROTATION_ANGLE_RADIANS then
        return Quat.normalize(q)
    end
    local bodyRotation = Quat.fromAxisAngle(bodyRateRadiansPerSecond, rotationAngleRadians)
    return Quat.normalize(Quat.multiply(q, bodyRotation))
end

function Quat.forward(q: Quat): Vec3.Vec3
    return Quat.rotate(q, Vec3.new(0, 0, -1))
end

function Quat.up(q: Quat): Vec3.Vec3
    return Quat.rotate(q, Vec3.new(0, 1, 0))
end

function Quat.right(q: Quat): Vec3.Vec3
    return Quat.rotate(q, Vec3.new(1, 0, 0))
end

return Quat
