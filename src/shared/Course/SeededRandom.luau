--!strict
local MODULUS = 2147483647
local MULTIPLIER = 48271

export type SeededRandom = { state: number }

local SeededRandom = {}

function SeededRandom.new(seed: number): SeededRandom
    local state = math.floor(math.abs(seed)) % MODULUS
    if state == 0 then
        state = 1
    end
    return { state = state }
end

function SeededRandom.nextUnit(random: SeededRandom): number
    random.state = (random.state * MULTIPLIER) % MODULUS
    return (random.state - 1) / (MODULUS - 1)
end

function SeededRandom.range(random: SeededRandom, minimum: number, maximum: number): number
    return minimum + (maximum - minimum) * SeededRandom.nextUnit(random)
end

function SeededRandom.chance(random: SeededRandom, probability: number): boolean
    return SeededRandom.nextUnit(random) < probability
end

return SeededRandom
