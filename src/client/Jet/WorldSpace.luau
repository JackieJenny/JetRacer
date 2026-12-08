--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Quat = require(Shared.Math.Quat)
local Units = require(Shared.Units)
local Vec3 = require(Shared.Math.Vec3)

local WorldSpace = {}

function WorldSpace.toStuds(meters: Vec3.Vec3): Vector3
    return Vector3.new(
        Units.metersToStuds(meters.x),
        Units.metersToStuds(meters.y),
        Units.metersToStuds(meters.z)
    )
end

function WorldSpace.rotationCFrame(orientation: Quat.Quat): CFrame
    return CFrame.new(0, 0, 0, orientation.x, orientation.y, orientation.z, orientation.w)
end

function WorldSpace.poseCFrame(positionMeters: Vec3.Vec3, orientation: Quat.Quat): CFrame
    return CFrame.new(WorldSpace.toStuds(positionMeters)) * WorldSpace.rotationCFrame(orientation)
end

return WorldSpace
