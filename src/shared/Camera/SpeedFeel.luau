--!strict
local CriticalDamping = require("../Control/CriticalDamping")
local Vec3 = require("../Math/Vec3")

export type KickState = { kickDegrees: number, kickRateDegreesPerSecond: number }
export type ColorBoost = { contrast: number, saturation: number }

local CONFIG = table.freeze({
    restFieldOfViewDegrees = 70,
    machOneFieldOfViewDegrees = 90,
    kickDegreesPerMetersPerSecondSquared = 0.7,
    maxWideningKickDegrees = 10,
    maxNarrowingKickDegrees = 8,
    kickSettleAngularFrequencyRadPerSec = 9.5,
    effectOnsetAirspeedMetersPerSecond = 150,
    effectFullAirspeedMetersPerSecond = 340,
    terrainFarMeters = 100,
    terrainCloseMeters = 10,
    driveTimeConstantSeconds = 0.07,
    fullSpeedContrastBoost = 0.12,
    lowAndFastContrastBoost = 0.05,
    fullSpeedSaturationBoost = 0.15,
})

local SpeedFeel = {}

local function fractionBetween(value: number, startValue: number, endValue: number): number
    return math.clamp((value - startValue) / (endValue - startValue), 0, 1)
end

function SpeedFeel.fieldOfViewDegrees(mach: number, kickDegrees: number): number
    local machBlend = math.clamp(mach, 0, 1)
    local speedFieldOfViewDegrees = CONFIG.restFieldOfViewDegrees
        + (CONFIG.machOneFieldOfViewDegrees - CONFIG.restFieldOfViewDegrees) * machBlend
    return speedFieldOfViewDegrees + kickDegrees
end

function SpeedFeel.kickTargetDegrees(accelerationMetersPerSecondSquared: number): number
    return math.clamp(
        accelerationMetersPerSecondSquared * CONFIG.kickDegreesPerMetersPerSecondSquared,
        -CONFIG.maxNarrowingKickDegrees,
        CONFIG.maxWideningKickDegrees
    )
end

function SpeedFeel.initialKick(): KickState
    return { kickDegrees = 0, kickRateDegreesPerSecond = 0 }
end

function SpeedFeel.stepKick(
    kick: KickState,
    accelerationMetersPerSecondSquared: number,
    frameSeconds: number
): KickState
    local kickAsVector, rateAsVector = CriticalDamping.step(
        Vec3.new(kick.kickDegrees, 0, 0),
        Vec3.new(kick.kickRateDegreesPerSecond, 0, 0),
        Vec3.new(SpeedFeel.kickTargetDegrees(accelerationMetersPerSecondSquared), 0, 0),
        CONFIG.kickSettleAngularFrequencyRadPerSec,
        math.max(frameSeconds, 0)
    )
    return { kickDegrees = kickAsVector.x, kickRateDegreesPerSecond = rateAsVector.x }
end

function SpeedFeel.speedFactor(airspeedMetersPerSecond: number): number
    return fractionBetween(
        airspeedMetersPerSecond,
        CONFIG.effectOnsetAirspeedMetersPerSecond,
        CONFIG.effectFullAirspeedMetersPerSecond
    )
end

function SpeedFeel.terrainFactor(proximityDistanceMeters: number): number
    return fractionBetween(proximityDistanceMeters, CONFIG.terrainFarMeters, CONFIG.terrainCloseMeters)
end

function SpeedFeel.lowAndFastIntensity(speedFactor: number, terrainFactor: number): number
    return speedFactor * terrainFactor
end

function SpeedFeel.easedTowards(current: number, target: number, frameSeconds: number): number
    local blend = 1 - math.exp(-math.max(frameSeconds, 0) / CONFIG.driveTimeConstantSeconds)
    return current + (target - current) * blend
end

function SpeedFeel.colorBoost(speedFactor: number, lowAndFastIntensity: number): ColorBoost
    return {
        contrast = CONFIG.fullSpeedContrastBoost * speedFactor
            + CONFIG.lowAndFastContrastBoost * lowAndFastIntensity,
        saturation = CONFIG.fullSpeedSaturationBoost * speedFactor,
    }
end

return SpeedFeel
