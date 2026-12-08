--!strict
local Types = require("../Types")

local AirframeDamage = {}

local INTACT_DAMAGE = 0
local DESTROYED_DAMAGE = 1

local function clamp01(value: number): number
    return math.clamp(value, 0, 1)
end

local function excessLoadFactorG(loadFactorG: number, limits: Types.AirframeLimits): number
    return math.max(0, loadFactorG - limits.positiveDamageOnsetG, limits.negativeDamageOnsetG - loadFactorG)
end

function AirframeDamage.initial(): Types.AirframeState
    return { damage = INTACT_DAMAGE, destroyed = false }
end

function AirframeDamage.proximityFactor(distanceMeters: number, limits: Types.AirframeLimits): number
    local fadeSpanMeters = limits.proximityRangeMeters - limits.fullProximityMeters
    return clamp01((limits.proximityRangeMeters - distanceMeters) / fadeSpanMeters)
end

function AirframeDamage.netDamageRatePerSecond(
    loadFactorG: number,
    proximityFactor: number,
    limits: Types.AirframeLimits,
    boosting: boolean?
): number
    local boostDamageRate = if boosting == true then limits.boostDamagePerSecond else 0
    local damageRate = limits.damagePerGPerSecond * excessLoadFactorG(loadFactorG, limits) + boostDamageRate
    local damageShare = if proximityFactor > 0 then 0 else 1
    return damageRate * damageShare - limits.healPerSecond * proximityFactor
end

function AirframeDamage.advance(
    airframe: Types.AirframeState,
    loadFactorG: number,
    proximityMeters: number,
    limits: Types.AirframeLimits,
    dt: number,
    boosting: boolean?
): Types.AirframeState
    local proximityFactor = AirframeDamage.proximityFactor(proximityMeters, limits)
    local netRate = AirframeDamage.netDamageRatePerSecond(loadFactorG, proximityFactor, limits, boosting)
    local damage = clamp01(airframe.damage + netRate * dt)
    return { damage = damage, destroyed = airframe.destroyed or damage >= DESTROYED_DAMAGE }
end

return AirframeDamage
