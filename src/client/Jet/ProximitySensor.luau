--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ProximityRays = require(Shared.Control.ProximityRays)
local Quat = require(Shared.Math.Quat)
local Units = require(Shared.Units)
local Vec3 = require(Shared.Math.Vec3)
local WorldSpace = require(script.Parent.WorldSpace)

export type ProximityReading = { distanceMeters: number, isStraightDown: boolean }

local NOTHING_NEARBY: ProximityReading = table.freeze({ distanceMeters = math.huge, isStraightDown = false })

local ProximitySensor = {}
ProximitySensor.__index = ProximitySensor

export type ProximitySensor = typeof(setmetatable(
    {} :: { params: RaycastParams, rangeMeters: number },
    ProximitySensor
))

function ProximitySensor.new(excludeInstances: { Instance }, rangeMeters: number): ProximitySensor
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = excludeInstances
    return setmetatable({ params = params, rangeMeters = rangeMeters }, ProximitySensor)
end

function ProximitySensor.sample(
    self: ProximitySensor,
    positionMeters: Vec3.Vec3,
    orientation: Quat.Quat
): ProximityReading
    local originStuds = WorldSpace.toStuds(positionMeters)
    local nearest = NOTHING_NEARBY
    for _, ray in ProximityRays.directions(orientation) do
        local rayStuds = WorldSpace.toStuds(Vec3.scale(ray.direction, self.rangeMeters))
        local hit = workspace:Raycast(originStuds, rayStuds, self.params)
        if hit then
            local distanceMeters = Units.studsToMeters(hit.Distance)
            if distanceMeters < nearest.distanceMeters then
                nearest = { distanceMeters = distanceMeters, isStraightDown = ray.isStraightDown }
            end
        end
    end
    return nearest
end

return ProximitySensor
