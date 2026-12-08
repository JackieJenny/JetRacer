--!strict
local Physics = require("../Physics")
local SeededRandom = require("./SeededRandom")

export type LayoutConfig = {
    seed: number,
    designSpeedMetersPerSecond: number,
    minBendLoadFactor: number,
    maxBendLoadFactor: number,
    minBendSweepRadians: number,
    maxBendSweepRadians: number,
    minStraightMeters: number,
    maxStraightMeters: number,
    runInStraightMeters: number,
    runOutStraightMeters: number,
    targetLengthMeters: number,
    boundsHalfExtentMeters: number,
    minimumSeparationMeters: number,
    separationCheckSpacingMeters: number,
    sameDirectionChance: number,
    turnInboundFraction: number,
    maxCandidateRetries: number,
    maxAttempts: number,
    minFloorMeters: number,
    maxFloorMeters: number,
    maxFloorGradient: number,
    maxFloorPullG: number,
}

export type Segment = {
    startDistanceMeters: number,
    lengthMeters: number,
    startX: number,
    startZ: number,
    startHeadingRadians: number,
    curvaturePerMeter: number,
    loadFactor: number?,
    startFloorMeters: number,
    endFloorMeters: number,
}

export type Layout = {
    segments: { Segment },
    lengthMeters: number,
}

export type PathPoint = {
    x: number,
    z: number,
    floorMeters: number,
    headingRadians: number,
    distanceMeters: number,
}

type CheckPoint = { x: number, z: number, distanceMeters: number }

local START_INBOUND_FRACTION = 0.9
local START_LATERAL_FRACTION = 0.5
local START_HEADING_RADIANS = -math.pi / 2
local SMOOTHSTEP_MAX_SLOPE_FACTOR = 1.5
local SMOOTHSTEP_MAX_CURVATURE_FACTOR = 6
local EXCLUSION_WINDOW_SEPARATIONS = 2
local FIRST_TURN_LEFT_CHANCE = 0.5

local CanyonLayout = {}

function CanyonLayout.bendRadiusMeters(speedMetersPerSecond: number, loadFactor: number): number
    local lateralAccelerationG = math.sqrt(loadFactor * loadFactor - 1)
    return speedMetersPerSecond
        * speedMetersPerSecond
        / (Physics.STANDARD_GRAVITY_METERS_PER_SECOND_SQUARED * lateralAccelerationG)
end

function CanyonLayout.exclusionWindowMeters(config: LayoutConfig): number
    return EXCLUSION_WINDOW_SEPARATIONS * config.minimumSeparationMeters
end

local function smoothstep(fraction: number): number
    return fraction * fraction * (3 - 2 * fraction)
end

local function pointOnSegment(segment: Segment, localDistanceMeters: number): PathPoint
    local curvature = segment.curvaturePerMeter
    local startHeading = segment.startHeadingRadians
    local heading = startHeading + curvature * localDistanceMeters
    local x, z
    if curvature == 0 then
        x = segment.startX + math.cos(startHeading) * localDistanceMeters
        z = segment.startZ + math.sin(startHeading) * localDistanceMeters
    else
        x = segment.startX + (math.sin(heading) - math.sin(startHeading)) / curvature
        z = segment.startZ - (math.cos(heading) - math.cos(startHeading)) / curvature
    end
    local fraction = math.clamp(localDistanceMeters / segment.lengthMeters, 0, 1)
    local floorChange = segment.endFloorMeters - segment.startFloorMeters
    return {
        x = x,
        z = z,
        floorMeters = segment.startFloorMeters + floorChange * smoothstep(fraction),
        headingRadians = heading,
        distanceMeters = segment.startDistanceMeters + localDistanceMeters,
    }
end

local function segmentEnd(segment: Segment): PathPoint
    return pointOnSegment(segment, segment.lengthMeters)
end

local function newSegment(
    start: PathPoint,
    lengthMeters: number,
    curvaturePerMeter: number,
    loadFactor: number?,
    endFloorMeters: number
): Segment
    return {
        startDistanceMeters = start.distanceMeters,
        lengthMeters = lengthMeters,
        startX = start.x,
        startZ = start.z,
        startHeadingRadians = start.headingRadians,
        curvaturePerMeter = curvaturePerMeter,
        loadFactor = loadFactor,
        startFloorMeters = start.floorMeters,
        endFloorMeters = endFloorMeters,
    }
end

local function maxFloorChangeMeters(config: LayoutConfig, lengthMeters: number): number
    local gradientLimited = config.maxFloorGradient * lengthMeters / SMOOTHSTEP_MAX_SLOPE_FACTOR
    local speedSquared = config.designSpeedMetersPerSecond * config.designSpeedMetersPerSecond
    local pullLimited = config.maxFloorPullG
        * Physics.STANDARD_GRAVITY_METERS_PER_SECOND_SQUARED
        * lengthMeters
        * lengthMeters
        / (SMOOTHSTEP_MAX_CURVATURE_FACTOR * speedSquared)
    return math.min(gradientLimited, pullLimited)
end

local function chooseEndFloor(
    config: LayoutConfig,
    random: SeededRandom.SeededRandom,
    startFloorMeters: number,
    lengthMeters: number
): number
    local limit = maxFloorChangeMeters(config, lengthMeters)
    local target = SeededRandom.range(random, config.minFloorMeters, config.maxFloorMeters)
    return math.clamp(target, startFloorMeters - limit, startFloorMeters + limit)
end

local function chooseTurnDirection(
    config: LayoutConfig,
    random: SeededRandom.SeededRandom,
    bendStart: PathPoint,
    lastTurnDirection: number
): number
    local inboundLimit = config.turnInboundFraction * config.boundsHalfExtentMeters
    if math.max(math.abs(bendStart.x), math.abs(bendStart.z)) > inboundLimit then
        local towardOriginCross = math.cos(bendStart.headingRadians) * -bendStart.z
            - math.sin(bendStart.headingRadians) * -bendStart.x
        return if towardOriginCross >= 0 then 1 else -1
    end
    if SeededRandom.chance(random, config.sameDirectionChance) then
        return lastTurnDirection
    end
    return -lastTurnDirection
end

local function checkPointsAlong(segment: Segment, spacingMeters: number): { CheckPoint }
    local count = math.max(1, math.ceil(segment.lengthMeters / spacingMeters))
    local points: { CheckPoint } = {}
    for index = 1, count do
        local point = pointOnSegment(segment, segment.lengthMeters * index / count)
        table.insert(points, { x = point.x, z = point.z, distanceMeters = point.distanceMeters })
    end
    return points
end

local function isInsideBounds(config: LayoutConfig, point: CheckPoint): boolean
    local limit = config.boundsHalfExtentMeters
    return math.abs(point.x) <= limit and math.abs(point.z) <= limit
end

local function keepsSeparation(config: LayoutConfig, accepted: { CheckPoint }, point: CheckPoint): boolean
    local window = CanyonLayout.exclusionWindowMeters(config)
    local separationSquared = config.minimumSeparationMeters * config.minimumSeparationMeters
    for _, earlier in accepted do
        if point.distanceMeters - earlier.distanceMeters >= window then
            local dx = point.x - earlier.x
            local dz = point.z - earlier.z
            if dx * dx + dz * dz < separationSquared then
                return false
            end
        end
    end
    return true
end

local function tryCommit(config: LayoutConfig, accepted: { CheckPoint }, candidates: { Segment }): boolean
    local pending: { CheckPoint } = table.clone(accepted)
    for _, segment in candidates do
        for _, point in checkPointsAlong(segment, config.separationCheckSpacingMeters) do
            if not isInsideBounds(config, point) or not keepsSeparation(config, pending, point) then
                return false
            end
            table.insert(pending, point)
        end
    end
    table.move(pending, #accepted + 1, #pending, #accepted + 1, accepted)
    return true
end

local function buildStraight(
    config: LayoutConfig,
    random: SeededRandom.SeededRandom,
    start: PathPoint,
    lengthMeters: number
): Segment
    return newSegment(
        start,
        lengthMeters,
        0,
        nil,
        chooseEndFloor(config, random, start.floorMeters, lengthMeters)
    )
end

local function buildStraightAndBend(
    config: LayoutConfig,
    random: SeededRandom.SeededRandom,
    start: PathPoint,
    lastTurnDirection: number
): ({ Segment }, number)
    local straightLength = SeededRandom.range(random, config.minStraightMeters, config.maxStraightMeters)
    local straight = buildStraight(config, random, start, straightLength)
    local bendStart = segmentEnd(straight)
    local turnDirection = chooseTurnDirection(config, random, bendStart, lastTurnDirection)
    local loadFactor = SeededRandom.range(random, config.minBendLoadFactor, config.maxBendLoadFactor)
    local radius = CanyonLayout.bendRadiusMeters(config.designSpeedMetersPerSecond, loadFactor)
    local sweep = SeededRandom.range(random, config.minBendSweepRadians, config.maxBendSweepRadians)
    local bendLength = radius * sweep
    local bendEndFloor = chooseEndFloor(config, random, bendStart.floorMeters, bendLength)
    local bend = newSegment(bendStart, bendLength, turnDirection / radius, loadFactor, bendEndFloor)
    return { straight, bend }, turnDirection
end

local function startPoint(config: LayoutConfig, random: SeededRandom.SeededRandom): PathPoint
    local lateralLimit = START_LATERAL_FRACTION * config.boundsHalfExtentMeters
    return {
        x = SeededRandom.range(random, -lateralLimit, lateralLimit),
        z = START_INBOUND_FRACTION * config.boundsHalfExtentMeters,
        floorMeters = SeededRandom.range(random, config.minFloorMeters, config.maxFloorMeters),
        headingRadians = START_HEADING_RADIANS,
        distanceMeters = 0,
    }
end

local function appendSegments(segments: { Segment }, additions: { Segment }): PathPoint
    for _, segment in additions do
        table.insert(segments, segment)
    end
    return segmentEnd(segments[#segments])
end

local function generateAttempt(config: LayoutConfig, random: SeededRandom.SeededRandom): Layout?
    local start = startPoint(config, random)
    local accepted: { CheckPoint } = { { x = start.x, z = start.z, distanceMeters = 0 } }
    local segments: { Segment } = {}
    local runIn = newSegment(start, config.runInStraightMeters, 0, nil, start.floorMeters)
    if not tryCommit(config, accepted, { runIn }) then
        return nil
    end
    local cursor = appendSegments(segments, { runIn })
    local lastTurnDirection = if SeededRandom.chance(random, FIRST_TURN_LEFT_CHANCE) then 1 else -1
    while cursor.distanceMeters < config.targetLengthMeters - config.runOutStraightMeters do
        local committed = false
        for _ = 1, config.maxCandidateRetries do
            local candidates, turnDirection = buildStraightAndBend(config, random, cursor, lastTurnDirection)
            if tryCommit(config, accepted, candidates) then
                cursor = appendSegments(segments, candidates)
                lastTurnDirection = turnDirection
                committed = true
                break
            end
        end
        if not committed then
            return nil
        end
    end
    local runOut = buildStraight(config, random, cursor, config.runOutStraightMeters)
    if not tryCommit(config, accepted, { runOut }) then
        return nil
    end
    local finish = appendSegments(segments, { runOut })
    return { segments = segments, lengthMeters = finish.distanceMeters }
end

function CanyonLayout.generate(config: LayoutConfig): Layout
    local random = SeededRandom.new(config.seed)
    for _ = 1, config.maxAttempts do
        local layout = generateAttempt(config, random)
        if layout then
            return layout
        end
    end
    error(string.format("no canyon layout fits after %d attempts (seed %d)", config.maxAttempts, config.seed))
end

local function segmentIndexAt(layout: Layout, distanceMeters: number): number
    local low, high = 1, #layout.segments
    while low < high do
        local middle = (low + high + 1) // 2
        if layout.segments[middle].startDistanceMeters <= distanceMeters then
            low = middle
        else
            high = middle - 1
        end
    end
    return low
end

function CanyonLayout.pointAt(layout: Layout, distanceMeters: number): PathPoint
    local clamped = math.clamp(distanceMeters, 0, layout.lengthMeters)
    local segment = layout.segments[segmentIndexAt(layout, clamped)]
    return pointOnSegment(segment, clamped - segment.startDistanceMeters)
end

function CanyonLayout.sample(layout: Layout, spacingMeters: number): { PathPoint }
    local count = math.max(1, math.ceil(layout.lengthMeters / spacingMeters))
    local points: { PathPoint } = {}
    for index = 0, count do
        table.insert(points, CanyonLayout.pointAt(layout, layout.lengthMeters * index / count))
    end
    return points
end

function CanyonLayout.minimumBendRadiusMeters(config: LayoutConfig): number
    return CanyonLayout.bendRadiusMeters(config.designSpeedMetersPerSecond, config.maxBendLoadFactor)
end

return CanyonLayout
