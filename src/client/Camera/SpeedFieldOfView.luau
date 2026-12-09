--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpeedFeel = require(Shared.Camera.SpeedFeel)

local SpeedFieldOfView = {}
SpeedFieldOfView.__index = SpeedFieldOfView

export type SpeedFieldOfView = typeof(setmetatable(
    {} :: { camera: Camera, kick: SpeedFeel.KickState },
    SpeedFieldOfView
))

function SpeedFieldOfView.new(camera: Camera): SpeedFieldOfView
    return setmetatable({ camera = camera, kick = SpeedFeel.initialKick() }, SpeedFieldOfView)
end

function SpeedFieldOfView.reset(self: SpeedFieldOfView)
    self.kick = SpeedFeel.initialKick()
end

function SpeedFieldOfView.update(
    self: SpeedFieldOfView,
    mach: number,
    accelerationMetersPerSecondSquared: number,
    frameSeconds: number
)
    self.kick = SpeedFeel.stepKick(self.kick, accelerationMetersPerSecondSquared, frameSeconds)
    self.camera.FieldOfView = SpeedFeel.fieldOfViewDegrees(mach, self.kick.kickDegrees)
end

return SpeedFieldOfView
