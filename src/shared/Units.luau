--!strict
local STUDS_PER_METER = 1
local SECONDS_PER_HOUR = 3600
local METERS_PER_KILOMETER = 1000
local METERS_PER_NAUTICAL_MILE = 1852

local Units = {
    STUDS_PER_METER = STUDS_PER_METER,
}

function Units.metersToStuds(meters: number): number
    return meters * STUDS_PER_METER
end

function Units.studsToMeters(studs: number): number
    return studs / STUDS_PER_METER
end

function Units.metersPerSecondToKmh(metersPerSecond: number): number
    return metersPerSecond * SECONDS_PER_HOUR / METERS_PER_KILOMETER
end

function Units.metersPerSecondToKnots(metersPerSecond: number): number
    return metersPerSecond * SECONDS_PER_HOUR / METERS_PER_NAUTICAL_MILE
end

return Units
