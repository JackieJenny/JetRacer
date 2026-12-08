--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Quat = require(Shared.Math.Quat)
local Types = require(Shared.Types)
local Vec3 = require(Shared.Math.Vec3)
local WorldSpace = require(script.Parent.WorldSpace)

local Collision = {}

function Collision.sweep(
    fromMeters: Vec3.Vec3,
    toMeters: Vec3.Vec3,
    orientation: Quat.Quat,
    box: Types.CollisionBox,
    ignore: { Instance }
): RaycastResult?
    local displacementMeters = Vec3.sub(toMeters, fromMeters)
    if Vec3.length(displacementMeters) == 0 then
        return nil
    end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignore
    local boxCFrame = WorldSpace.poseCFrame(fromMeters, orientation)
        * CFrame.new(WorldSpace.toStuds(box.centerOffsetM))
    return workspace:Blockcast(
        boxCFrame,
        WorldSpace.toStuds(box.sizeM),
        WorldSpace.toStuds(displacementMeters),
        params
    )
end

return Collision
