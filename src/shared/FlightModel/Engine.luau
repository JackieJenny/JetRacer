--!strict
local Atmosphere = require("../Atmosphere")
local Lookup = require("../Math/Lookup")
local Types = require("../Types")

local AFTERBURNER_THRESHOLD_SPOOL = 0.9
local AFTERBURNER_SPOOL_SPAN = 1 - AFTERBURNER_THRESHOLD_SPOOL
local IDLE_SPOOL = 0
local FULL_SPOOL = 1
local DENSEST_AIR_RATIO = Atmosphere.densityAt(-math.huge) / Atmosphere.densityAt(0)

local Engine = {
    AFTERBURNER_THRESHOLD = AFTERBURNER_THRESHOLD_SPOOL,
}

function Engine.advanceSpool(
    spool: number,
    throttle: number,
    config: Types.AircraftConfig,
    dt: number
): number
    local lagFraction = 1 - math.exp(-dt / config.spoolTimeConstantSec)
    return spool + (throttle - spool) * lagFraction
end

function Engine.thrust(
    spool: number,
    mach: number,
    densityRatio: number,
    config: Types.AircraftConfig
): number
    local clampedSpool = math.clamp(spool, IDLE_SPOOL, FULL_SPOOL)
    local clampedDensityRatio = math.clamp(densityRatio, 0, DENSEST_AIR_RATIO)
    local militaryThrustN = Lookup.sample1D(config.militaryThrustN, mach)
    local machThrustN
    if clampedSpool <= AFTERBURNER_THRESHOLD_SPOOL then
        machThrustN = militaryThrustN * clampedSpool / AFTERBURNER_THRESHOLD_SPOOL
    else
        local afterburnerBlend = (clampedSpool - AFTERBURNER_THRESHOLD_SPOOL) / AFTERBURNER_SPOOL_SPAN
        local afterburnerThrustN = Lookup.sample1D(config.afterburnerThrustN, mach)
        machThrustN = militaryThrustN + (afterburnerThrustN - militaryThrustN) * afterburnerBlend
    end
    return machThrustN * clampedDensityRatio
end

function Engine.boostThrust(mach: number, densityRatio: number, config: Types.AircraftConfig): number
    local clampedDensityRatio = math.clamp(densityRatio, 0, DENSEST_AIR_RATIO)
    local afterburnerThrustN = Lookup.sample1D(config.afterburnerThrustN, mach)
    return afterburnerThrustN * (config.boostThrustMultiplier - 1) * clampedDensityRatio
end

return Engine
