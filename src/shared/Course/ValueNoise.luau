--!strict
local HASH_MODULUS = 4294967296
local FIRST_PRIME = 374761393
local SECOND_PRIME = 668265263
local SEED_PRIME = 2246822519
local MIXING_MULTIPLIER = 69069
local FIRST_SHIFT = 13
local SECOND_SHIFT = 16
local LOW_BITS_RANGE = 65536
local LOW_BITS_MAXIMUM = LOW_BITS_RANGE - 1

local ValueNoise = {}

local function latticeValue(seed: number, column: number, row: number): number
    local hash = (column * FIRST_PRIME + row * SECOND_PRIME + seed * SEED_PRIME) % HASH_MODULUS
    hash = bit32.bxor(hash, bit32.rshift(hash, FIRST_SHIFT))
    hash = (hash * MIXING_MULTIPLIER) % HASH_MODULUS
    hash = bit32.bxor(hash, bit32.rshift(hash, SECOND_SHIFT))
    return 2 * (hash % LOW_BITS_RANGE) / LOW_BITS_MAXIMUM - 1
end

local function smoothstep(fraction: number): number
    return fraction * fraction * (3 - 2 * fraction)
end

local function lerp(from: number, to: number, fraction: number): number
    return from + (to - from) * fraction
end

function ValueNoise.sample(seed: number, x: number, y: number): number
    local column = math.floor(x)
    local row = math.floor(y)
    local across = smoothstep(x - column)
    local down = smoothstep(y - row)
    local top = lerp(latticeValue(seed, column, row), latticeValue(seed, column + 1, row), across)
    local bottom = lerp(latticeValue(seed, column, row + 1), latticeValue(seed, column + 1, row + 1), across)
    return lerp(top, bottom, down)
end

return ValueNoise
