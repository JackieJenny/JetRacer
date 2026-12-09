--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CockpitHead = require(Shared.Camera.CockpitHead)
local Quat = require(Shared.Math.Quat)
local JetModel = require(script.Parent.Parent.Jet.JetModel)
local WorldSpace = require(script.Parent.Parent.Jet.WorldSpace)

local PILOT_EYE_OFFSET = CFrame.new(WorldSpace.toStuds(JetModel.PILOT_EYE_OFFSET_METERS))

local CockpitCamera = {}
CockpitCamera.__index = CockpitCamera

export type CockpitCamera = typeof(setmetatable(
    {} :: { camera: Camera, head: CockpitHead.HeadState? },
    CockpitCamera
))

function CockpitCamera.new(camera: Camera): CockpitCamera
    return setmetatable({ camera = camera, head = nil :: CockpitHead.HeadState? }, CockpitCamera)
end

function CockpitCamera.reset(self: CockpitCamera)
    self.head = nil
end

function CockpitCamera.update(
    self: CockpitCamera,
    jetPivot: CFrame,
    jetOrientation: Quat.Quat,
    aim: Quat.Quat,
    frameSeconds: number
)
    local targetAngles = CockpitHead.targetAngles(jetOrientation, Quat.forward(aim), CockpitHead.TUNING)
    local head = CockpitHead.step(self.head, targetAngles, frameSeconds)
    self.head = head
    self.camera.CameraType = Enum.CameraType.Scriptable
    self.camera.CFrame = jetPivot
        * PILOT_EYE_OFFSET
        * WorldSpace.rotationCFrame(CockpitHead.lookRotation(head.angles))
end

return CockpitCamera
