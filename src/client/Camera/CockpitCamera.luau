--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Quat = require(Shared.Math.Quat)
local JetModel = require(script.Parent.Parent.Jet.JetModel)
local WorldSpace = require(script.Parent.Parent.Jet.WorldSpace)

local PILOT_EYE_OFFSET = CFrame.new(WorldSpace.toStuds(JetModel.PILOT_EYE_OFFSET_METERS))
local AIM_ALONG_JET_UP_DOT_LIMIT = 0.999

local CockpitCamera = {}
CockpitCamera.__index = CockpitCamera

export type CockpitCamera = typeof(setmetatable({} :: { camera: Camera }, CockpitCamera))

function CockpitCamera.new(camera: Camera): CockpitCamera
    return setmetatable({ camera = camera }, CockpitCamera)
end

local function rolledWithJet(eyePositionStuds: Vector3, aimRotation: CFrame, jetUp: Vector3): CFrame
    local aimLook = aimRotation.LookVector
    if math.abs(aimLook:Dot(jetUp)) > AIM_ALONG_JET_UP_DOT_LIMIT then
        return CFrame.new(eyePositionStuds) * aimRotation
    end
    return CFrame.lookAt(eyePositionStuds, eyePositionStuds + aimLook, jetUp)
end

function CockpitCamera.update(self: CockpitCamera, jetPivot: CFrame, aim: Quat.Quat)
    local eyePositionStuds = (jetPivot * PILOT_EYE_OFFSET).Position
    self.camera.CameraType = Enum.CameraType.Scriptable
    self.camera.CFrame = rolledWithJet(eyePositionStuds, WorldSpace.rotationCFrame(aim), jetPivot.UpVector)
end

return CockpitCamera
