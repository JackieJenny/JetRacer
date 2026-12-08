--!strict
export type Vec3 = { x: number, y: number, z: number }

local MINIMUM_NORMALIZABLE_LENGTH = 1e-9

local Vec3 = {}

Vec3.zero = { x = 0, y = 0, z = 0 } :: Vec3

function Vec3.new(x: number, y: number, z: number): Vec3
    return { x = x, y = y, z = z }
end

function Vec3.add(a: Vec3, b: Vec3): Vec3
    return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }
end

function Vec3.sub(a: Vec3, b: Vec3): Vec3
    return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
end

function Vec3.scale(v: Vec3, factor: number): Vec3
    return { x = v.x * factor, y = v.y * factor, z = v.z * factor }
end

function Vec3.dot(a: Vec3, b: Vec3): number
    return a.x * b.x + a.y * b.y + a.z * b.z
end

function Vec3.cross(a: Vec3, b: Vec3): Vec3
    return {
        x = a.y * b.z - a.z * b.y,
        y = a.z * b.x - a.x * b.z,
        z = a.x * b.y - a.y * b.x,
    }
end

function Vec3.length(v: Vec3): number
    return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
end

function Vec3.normalize(v: Vec3, fallback: Vec3): Vec3
    local vectorLength = Vec3.length(v)
    if vectorLength < MINIMUM_NORMALIZABLE_LENGTH then
        return fallback
    end
    return Vec3.scale(v, 1 / vectorLength)
end

return Vec3
