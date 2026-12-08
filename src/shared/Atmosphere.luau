--!strict
local Physics = require("./Physics")

local SEA_LEVEL_TEMPERATURE_KELVIN = 288.15
local SEA_LEVEL_PRESSURE_PASCALS = 101325
local LAPSE_RATE_KELVIN_PER_METER = 0.0065
local GAS_CONSTANT_JOULES_PER_KILOGRAM_KELVIN = 287.053
local HEAT_CAPACITY_RATIO = 1.4
local MIN_ALTITUDE_METERS = -500
local MAX_ALTITUDE_METERS = 11000

local PRESSURE_EXPONENT = Physics.STANDARD_GRAVITY_METERS_PER_SECOND_SQUARED
    / (GAS_CONSTANT_JOULES_PER_KILOGRAM_KELVIN * LAPSE_RATE_KELVIN_PER_METER)

local Atmosphere = {}

local function temperatureKelvinAt(clampedAltitudeMeters: number): number
    return SEA_LEVEL_TEMPERATURE_KELVIN - LAPSE_RATE_KELVIN_PER_METER * clampedAltitudeMeters
end

local function clampAltitude(altitudeMeters: number): number
    return math.clamp(altitudeMeters, MIN_ALTITUDE_METERS, MAX_ALTITUDE_METERS)
end

function Atmosphere.densityAt(altitudeMeters: number): number
    local clampedAltitudeMeters = clampAltitude(altitudeMeters)
    local temperatureKelvin = temperatureKelvinAt(clampedAltitudeMeters)
    local pressurePascals = SEA_LEVEL_PRESSURE_PASCALS
        * (temperatureKelvin / SEA_LEVEL_TEMPERATURE_KELVIN) ^ PRESSURE_EXPONENT
    return pressurePascals / (GAS_CONSTANT_JOULES_PER_KILOGRAM_KELVIN * temperatureKelvin)
end

function Atmosphere.speedOfSoundAt(altitudeMeters: number): number
    local temperatureKelvin = temperatureKelvinAt(clampAltitude(altitudeMeters))
    return math.sqrt(HEAT_CAPACITY_RATIO * GAS_CONSTANT_JOULES_PER_KILOGRAM_KELVIN * temperatureKelvin)
end

return Atmosphere
