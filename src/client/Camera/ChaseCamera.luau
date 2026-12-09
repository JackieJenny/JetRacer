--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CriticalDamping = require(Shared.Control.CriticalDamping)
local Quat = require(Shared.Math.Quat)
local SpeedFeel = require(Shared.Camera.SpeedFeel)
local Vec3 = require(Shared.Math.Vec3)
local WorldSpace = require(script.Parent.Parent.Jet.WorldSpace)

local OFFSET_BEHIND_STUDS = 35
local OFFSET_ABOVE_STUDS = 8
local FOLLOW_ANGULAR_FREQUENCY_RAD_PER_SEC = 8

local ChaseCamera = {}
ChaseCamera.__index = ChaseCamera

type OffsetFollow = { offsetStuds: Vec3.Vec3, velocityStudsPerSecond: Vec3.Vec3 }

export type ChaseCamera = typeof(setmetatable(
    {} :: { camera: Camera, follow: OffsetFollow?, kick: SpeedFeel.KickState },
    ChaseCamera
))

function ChaseCamera.new(camera: Camera): ChaseCamera
    camera.CameraType = Enum.CameraType.Scriptable
    return setmetatable(
        { camera = camera, follow = nil :: OffsetFollow?, kick = SpeedFeel.initialKick() },
        ChaseCamera
    )
end

function ChaseCamera.reset(self: ChaseCamera)
    self.follow = nil
    self.kick = SpeedFeel.initialKick()
end

local function toVec3(vector: Vector3): Vec3.Vec3
    return Vec3.new(vector.X, vector.Y, vector.Z)
end

local function toVector3(vector: Vec3.Vec3): Vector3
    return Vector3.new(vector.x, vector.y, vector.z)
end

local function followOffset(
    follow: OffsetFollow?,
    targetOffsetStuds: Vec3.Vec3,
    frameSeconds: number
): OffsetFollow
    if follow == nil then
        return { offsetStuds = targetOffsetStuds, velocityStudsPerSecond = Vec3.zero }
    end
    local offsetStuds, velocityStudsPerSecond = CriticalDamping.step(
        follow.offsetStuds,
        follow.velocityStudsPerSecond,
        targetOffsetStuds,
        FOLLOW_ANGULAR_FREQUENCY_RAD_PER_SEC,
        math.max(frameSeconds, 0)
    )
    return { offsetStuds = offsetStuds, velocityStudsPerSecond = velocityStudsPerSecond }
end

function ChaseCamera.update(
    self: ChaseCamera,
    jetPositionStuds: Vector3,
    aim: Quat.Quat,
    mach: number,
    accelerationMetersPerSecondSquared: number,
    frameSeconds: number
)
    local aimRotation = WorldSpace.rotationCFrame(aim)
    local targetOffsetStuds =
        aimRotation:VectorToWorldSpace(Vector3.new(0, OFFSET_ABOVE_STUDS, OFFSET_BEHIND_STUDS))
    local follow = followOffset(self.follow, toVec3(targetOffsetStuds), frameSeconds)
    self.follow = follow
    self.camera.CameraType = Enum.CameraType.Scriptable
    self.camera.CFrame = CFrame.new(jetPositionStuds + toVector3(follow.offsetStuds)) * aimRotation
    self.kick = SpeedFeel.stepKick(self.kick, accelerationMetersPerSecondSquared, frameSeconds)
    self.camera.FieldOfView = SpeedFeel.fieldOfViewDegrees(mach, self.kick.kickDegrees)
end

function ChaseCamera.viewportPoint(self: ChaseCamera, worldPositionStuds: Vector3): Vector2?
    local viewportPosition = self.camera:WorldToViewportPoint(worldPositionStuds)
    if viewportPosition.Z <= 0 then
        return nil
    end
    return Vector2.new(viewportPosition.X, viewportPosition.Y)
end

return ChaseCamera
