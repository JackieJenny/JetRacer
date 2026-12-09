--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpeedFeel = require(Shared.Camera.SpeedFeel)

local SpeedEffects = {}
SpeedEffects.__index = SpeedEffects

export type DriveInputs =
    { airspeedMetersPerSecond: number, proximityDistanceMeters: number, crashed: boolean }

export type SpeedEffects = typeof(setmetatable(
    {} :: { colorCorrection: ColorCorrectionEffect, speedFactor: number, terrainFactor: number },
    SpeedEffects
))

local function newColorCorrection(camera: Camera): ColorCorrectionEffect
    local colorCorrection = Instance.new("ColorCorrectionEffect")
    colorCorrection.Name = "SpeedColorBoost"
    colorCorrection.Contrast = 0
    colorCorrection.Saturation = 0
    colorCorrection.Parent = camera
    return colorCorrection
end

function SpeedEffects.new(camera: Camera): SpeedEffects
    return setmetatable(
        { colorCorrection = newColorCorrection(camera), speedFactor = 0, terrainFactor = 0 },
        SpeedEffects
    )
end

function SpeedEffects.reset(self: SpeedEffects)
    self.speedFactor = 0
    self.terrainFactor = 0
end

function SpeedEffects.update(self: SpeedEffects, drive: DriveInputs, frameSeconds: number)
    local targetSpeedFactor = if drive.crashed
        then 0
        else SpeedFeel.speedFactor(drive.airspeedMetersPerSecond)
    local targetTerrainFactor = if drive.crashed
        then 0
        else SpeedFeel.terrainFactor(drive.proximityDistanceMeters)
    self.speedFactor = SpeedFeel.easedTowards(self.speedFactor, targetSpeedFactor, frameSeconds)
    self.terrainFactor = SpeedFeel.easedTowards(self.terrainFactor, targetTerrainFactor, frameSeconds)

    local intensity = SpeedFeel.lowAndFastIntensity(self.speedFactor, self.terrainFactor)
    local boost = SpeedFeel.colorBoost(self.speedFactor, intensity)
    self.colorCorrection.Contrast = boost.contrast
    self.colorCorrection.Saturation = boost.saturation
end

return SpeedEffects
