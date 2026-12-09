--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Quat = require(Shared.Math.Quat)
local JetModel = require(script.Parent.Parent.Jet.JetModel)
local WorldSpace = require(script.Parent.Parent.Jet.WorldSpace)

local PILOT_EYE_OFFSET = CFrame.new(WorldSpace.toStuds(JetModel.PILOT_EYE_OFFSET_METERS))

local CockpitCamera = {}
CockpitCamera.__index = CockpitCamera

export type CockpitCamera = typeof(setmetatable({} :: { camera: Camera }, CockpitCamera))

function CockpitCamera.new(camera: Camera): CockpitCamera
    return setmetatable({ camera = camera }, CockpitCamera)
end

function CockpitCamera.update(self: CockpitCamera, jetPivot: CFrame, aim: Quat.Quat)
    local eyePositionStuds = (jetPivot * PILOT_EYE_OFFSET).Position
    self.camera.CameraType = Enum.CameraType.Scriptable
    self.camera.CFrame = CFrame.new(eyePositionStuds) * WorldSpace.rotationCFrame(aim)
end

return CockpitCamera
