--!strict
local Quat = require("../Math/Quat")
local Vec3 = require("../Math/Vec3")

export type Ray = { direction: Vec3.Vec3, isStraightDown: boolean }

local WORLD_STRAIGHT_DOWN = Vec3.new(0, -1, 0)

local function unit(x: number, y: number, z: number): Vec3.Vec3
    return Vec3.normalize(Vec3.new(x, y, z), Vec3.zero)
end

local BODY_RELATIVE_DIRECTIONS: { Vec3.Vec3 } = {
    unit(0, 0, -1),
    unit(0, 0, 1),
    unit(-1, 0, 0),
    unit(1, 0, 0),
    unit(0, 1, 0),
    unit(0, -1, -1),
    unit(0, -1, 1),
    unit(-1, -1, 0),
    unit(1, -1, 0),
}

local ProximityRays = {}

function ProximityRays.directions(orientation: Quat.Quat): { Ray }
    local rays: { Ray } = { { direction = WORLD_STRAIGHT_DOWN, isStraightDown = true } }
    for _, bodyDirection in BODY_RELATIVE_DIRECTIONS do
        table.insert(rays, { direction = Quat.rotate(orientation, bodyDirection), isStraightDown = false })
    end
    return rays
end

return ProximityRays
