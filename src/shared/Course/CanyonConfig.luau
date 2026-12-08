--!strict
local CanyonLayout = require("./CanyonLayout")

export type CanyonTier = { startHeightFraction: number, halfWidthMeters: number }

local layout: CanyonLayout.LayoutConfig = {
    seed = 20261208,
    designSpeedMetersPerSecond = 220,
    minBendLoadFactor = 5,
    maxBendLoadFactor = 9,
    minBendSweepRadians = math.rad(60),
    maxBendSweepRadians = math.rad(150),
    minStraightMeters = 300,
    maxStraightMeters = 1200,
    runInStraightMeters = 2000,
    runOutStraightMeters = 1500,
    targetLengthMeters = 30000,
    boundsHalfExtentMeters = 7200,
    minimumSeparationMeters = 700,
    separationCheckSpacingMeters = 50,
    sameDirectionChance = 0.3,
    turnInboundFraction = 0.7,
    maxCandidateRetries = 40,
    maxAttempts = 200,
    minFloorMeters = 10,
    maxFloorMeters = 70,
    maxFloorGradient = 0.06,
    maxFloorPullG = 1,
}

local tiers: { CanyonTier } = {
    { startHeightFraction = 0, halfWidthMeters = 90 },
    { startHeightFraction = 0.4, halfWidthMeters = 130 },
    { startHeightFraction = 0.75, halfWidthMeters = 180 },
}

return {
    layout = layout,
    tiers = tiers,
    plateauTopMeters = 300,
    rimWidthMeters = 400,
    groundHalfExtentMeters = 8000,
    airStartDistanceMeters = 200,
    airStartHeightAboveFloorMeters = 60,
}
