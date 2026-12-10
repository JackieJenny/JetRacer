--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CriticalDamping = require(Shared.Control.CriticalDamping)
local Quat = require(Shared.Math.Quat)
local Vec3 = require(Shared.Math.Vec3)
local JetModel = require(script.Parent.Parent.Jet.JetModel)
local WorldSpace = require(script.Parent.Parent.Jet.WorldSpace)

local PILOT_EYE_OFFSET = CFrame.new(WorldSpace.toStuds(JetModel.PILOT_EYE_OFFSET_METERS))
local AIM_ALONG_JET_UP_DOT_LIMIT = 0.999
local ROLL_FOLLOW_ANGULAR_FREQUENCY_RAD_PER_SEC = 30

local CockpitCamera = {}
CockpitCamera.__index = CockpitCamera

type UpFollow = { up: Vec3.Vec3, velocity: Vec3.Vec3 }

export type CockpitCamera = typeof(setmetatable({} :: { camera: Camera, upFollow: UpFollow? }, CockpitCamera))

function CockpitCamera.new(camera: Camera): CockpitCamera
    return setmetatable({ camera = camera, upFollow = nil :: UpFollow? }, CockpitCamera)
end

function CockpitCamera.reset(self: CockpitCamera)
    self.upFollow = nil
end

local function toVec3(vector: Vector3): Vec3.Vec3
    return Vec3.new(vector.X, vector.Y, vector.Z)
end

local function toVector3(vector: Vec3.Vec3): Vector3
    return Vector3.new(vector.x, vector.y, vector.z)
end

local function followJetUp(follow: UpFollow?, jetUp: Vec3.Vec3, frameSeconds: number): UpFollow
    if follow == nil then
        return { up = jetUp, velocity = Vec3.zero }
    end
    local up, velocity = CriticalDamping.step(
        follow.up,
        follow.velocity,
        jetUp,
        ROLL_FOLLOW_ANGULAR_FREQUENCY_RAD_PER_SEC,
        math.max(frameSeconds, 0)
    )
    return { up = up, velocity = velocity }
end

local function rolledWithView(eyePositionStuds: Vector3, aimRotation: CFrame, viewUp: Vector3): CFrame
    local aimLook = aimRotation.LookVector
    if viewUp.Magnitude == 0 or math.abs(aimLook:Dot(viewUp.Unit)) > AIM_ALONG_JET_UP_DOT_LIMIT then
        return CFrame.new(eyePositionStuds) * aimRotation
    end
    return CFrame.lookAt(eyePositionStuds, eyePositionStuds + aimLook, viewUp.Unit)
end

function CockpitCamera.update(self: CockpitCamera, jetPivot: CFrame, aim: Quat.Quat, frameSeconds: number)
    local upFollow = followJetUp(self.upFollow, toVec3(jetPivot.UpVector), frameSeconds)
    self.upFollow = upFollow
    local eyePositionStuds = (jetPivot * PILOT_EYE_OFFSET).Position
    self.camera.CameraType = Enum.CameraType.Scriptable
    self.camera.CFrame =
        rolledWithView(eyePositionStuds, WorldSpace.rotationCFrame(aim), toVector3(upFollow.up))
end

return CockpitCamera
