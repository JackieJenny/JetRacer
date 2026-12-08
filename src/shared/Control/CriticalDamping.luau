--!strict
local Vec3 = require("../Math/Vec3")

local CriticalDamping = {}

function CriticalDamping.step(
    position: Vec3.Vec3,
    velocity: Vec3.Vec3,
    target: Vec3.Vec3,
    angularFrequencyRadPerSec: number,
    dt: number
): (Vec3.Vec3, Vec3.Vec3)
    local omega = angularFrequencyRadPerSec
    local decay = math.exp(-omega * dt)
    local offset = Vec3.sub(position, target)
    local combined = Vec3.add(velocity, Vec3.scale(offset, omega))
    local nextOffset = Vec3.scale(Vec3.add(offset, Vec3.scale(combined, dt)), decay)
    local nextVelocity = Vec3.scale(Vec3.sub(velocity, Vec3.scale(combined, omega * dt)), decay)
    return Vec3.add(target, nextOffset), nextVelocity
end

return CriticalDamping
