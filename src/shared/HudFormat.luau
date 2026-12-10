--!strict
local AirframeDamage = require("./FlightModel/AirframeDamage")
local Engine = require("./FlightModel/Engine")
local Types = require("./Types")
local Units = require("./Units")

local LOAD_FACTOR_DISPLAY_STEP_G = 0.1
local AOA_DISPLAY_STEP_DEG = 0.1

local GREEN_BAND_MAX_DAMAGE_EXCLUSIVE = 0.5
local ORANGE_BAND_MAX_DAMAGE = 0.75

local HEALTH_PERCENT_FLOOR_TOLERANCE = 1e-9

local WARNING_FLASH_HZ = 3
local LOW_ALTITUDE_TEXT = "LOW ALTITUDE"
local TERRAIN_TEXT = "TERRAIN"
local FLASH_VISIBLE_FRACTION_OF_CYCLE = 0.5

export type HealthBand = "green" | "orange" | "red"
export type AirframeStatus = "PROTECTED" | "REPAIRING"
export type ProximityWarning = { text: string, flashHz: number, critical: boolean }

local HudFormat = {}

local function roundToNearest(value: number, step: number): number
    return math.floor(value / step + 0.5) * step
end

function HudFormat.formatSpeedKmh(metersPerSecond: number): string
    return string.format("%d km/h", roundToNearest(Units.metersPerSecondToKmh(metersPerSecond), 1))
end

function HudFormat.formatMach(mach: number): string
    return string.format("M %.2f", mach)
end

function HudFormat.formatG(loadFactorG: number): string
    return string.format("%.1f G", roundToNearest(loadFactorG, LOAD_FACTOR_DISPLAY_STEP_G))
end

function HudFormat.formatAoa(aoaRad: number): string
    return string.format("AOA %.1f°", roundToNearest(math.deg(aoaRad), AOA_DISPLAY_STEP_DEG))
end

function HudFormat.formatRadarAltitude(altitudeMeters: number?): string
    if altitudeMeters == nil then
        return "RALT ---"
    end
    return string.format("RALT %d m", roundToNearest(altitudeMeters, 1))
end

function HudFormat.healthBand(damage: number): HealthBand
    if damage < GREEN_BAND_MAX_DAMAGE_EXCLUSIVE then
        return "green"
    end
    if damage <= ORANGE_BAND_MAX_DAMAGE then
        return "orange"
    end
    return "red"
end

function HudFormat.formatHealth(damage: number): string
    return string.format("HEALTH %d%%", math.floor((1 - damage) * 100 + HEALTH_PERCENT_FLOOR_TOLERANCE))
end

function HudFormat.proximityWarning(
    distanceMeters: number,
    isStraightDown: boolean,
    limits: Types.AirframeLimits
): ProximityWarning?
    if not (distanceMeters <= limits.proximityRangeMeters) then
        return nil
    end
    return {
        text = if isStraightDown then LOW_ALTITUDE_TEXT else TERRAIN_TEXT,
        flashHz = WARNING_FLASH_HZ,
        critical = distanceMeters <= limits.fullProximityMeters,
    }
end

function HudFormat.advanceFlashPhase(phase: number, flashHz: number, frameSeconds: number): (number, boolean)
    local nextPhase = (phase + flashHz * frameSeconds) % 1
    return nextPhase, nextPhase < FLASH_VISIBLE_FRACTION_OF_CYCLE
end

local function isBeyondDamageOnset(loadFactorG: number, limits: Types.AirframeLimits): boolean
    return loadFactorG > limits.positiveDamageOnsetG or loadFactorG < limits.negativeDamageOnsetG
end

function HudFormat.airframeStatus(
    loadFactorG: number,
    proximityFactor: number,
    damage: number,
    limits: Types.AirframeLimits
): AirframeStatus?
    local netDamageRate = AirframeDamage.netDamageRatePerSecond(loadFactorG, proximityFactor, limits)
    local isStressed = isBeyondDamageOnset(loadFactorG, limits)
    if isStressed and netDamageRate <= 0 then
        return "PROTECTED"
    end
    if proximityFactor > 0 and damage > 0 and netDamageRate < 0 then
        return "REPAIRING"
    end
    return nil
end

function HudFormat.isAfterburnerLit(throttleSetting: number): boolean
    return throttleSetting > Engine.AFTERBURNER_THRESHOLD
end

return HudFormat
