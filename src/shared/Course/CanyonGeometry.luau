--!strict
local CanyonLayout = require("./CanyonLayout")
local ValueNoise = require("./ValueNoise")
local Vec3 = require("../Math/Vec3")

export type Surface = "Ground" | "Floor" | "Core" | "Rock"
export type Shape = "Block" | "Wedge"
export type Color = { red: number, green: number, blue: number }

export type Box = {
    centreX: number,
    centreY: number,
    centreZ: number,
    widthMeters: number,
    heightMeters: number,
    lengthMeters: number,
    headingRadians: number,
    pitchRadians: number,
    rollRadians: number,
    surface: Surface,
    shape: Shape,
    color: Color,
}

export type BoxAxes = { right: Vec3.Vec3, up: Vec3.Vec3, look: Vec3.Vec3 }

export type AirStart = { x: number, y: number, z: number, headingRadians: number }

export type Tier = { startHeightFraction: number, halfWidthMeters: number }

export type GeometryConfig = {
    tiers: { Tier },
    plateauTopMeters: number,
    rimWidthMeters: number,
    groundHalfExtentMeters: number,
    groundTileSizeMeters: number,
    groundThicknessMeters: number,
    burialDepthMeters: number,
    profileHeightFractions: { number },
    rimHalfWidthMeters: number,
    noiseSeed: number,
    bulgeAmplitudeMeters: number,
    noiseWavelengthAlongMeters: number,
    noiseWavelengthUpMeters: number,
    straightSpanMeters: number,
    coreStraightSpanMeters: number,
    bendSpanMeters: number,
    spanOverlapMeters: number,
    coreOverlapMeters: number,
    slabBackOverlapMeters: number,
    clearanceSampleSpacingMeters: number,
    strataColors: { Color },
    strataThicknessMeters: number,
    shadeVariationFraction: number,
    shadeNoiseSeed: number,
    rimLipWidthMeters: number,
    rimLipHeightMeters: number,
    rimLipEmbedMeters: number,
    floorUnderWallMeters: number,
    surfaceColors: { [Surface]: Color },
}

type Span = {
    distanceMeters: number,
    x: number,
    z: number,
    headingRadians: number,
    curvaturePerMeter: number,
    lengthMeters: number,
    startFloorMeters: number,
    centreFloorMeters: number,
    endFloorMeters: number,
}

type ProfilePoint = { lateralMeters: number, verticalMeters: number }

type Chord = {
    lower: ProfilePoint,
    upper: ProfilePoint,
    lengthMeters: number,
    lateralComponent: number,
    verticalComponent: number,
    leanRadians: number,
    thicknessMeters: number,
}

type ClearanceGrid = { cellSizeMeters: number, cells: { [string]: { CanyonLayout.PathPoint } } }

local OWN_PASS_LATERAL_FACTOR = 2

local CanyonGeometry = {}

function CanyonGeometry.axes(box: Box): BoxAxes
    local cosHeading, sinHeading = math.cos(box.headingRadians), math.sin(box.headingRadians)
    local cosPitch, sinPitch = math.cos(box.pitchRadians), math.sin(box.pitchRadians)
    local cosRoll, sinRoll = math.cos(box.rollRadians), math.sin(box.rollRadians)
    local right = Vec3.new(-sinHeading, 0, cosHeading)
    local up = Vec3.new(-cosHeading * sinPitch, cosPitch, -sinHeading * sinPitch)
    return {
        right = Vec3.add(Vec3.scale(right, cosRoll), Vec3.scale(up, sinRoll)),
        up = Vec3.add(Vec3.scale(right, -sinRoll), Vec3.scale(up, cosRoll)),
        look = Vec3.new(cosHeading * cosPitch, sinPitch, sinHeading * cosPitch),
    }
end

function CanyonGeometry.airStart(
    layout: CanyonLayout.Layout,
    distanceMeters: number,
    heightAboveFloorMeters: number
): AirStart
    local point = CanyonLayout.pointAt(layout, distanceMeters)
    return {
        x = point.x,
        y = point.floorMeters + heightAboveFloorMeters,
        z = point.z,
        headingRadians = point.headingRadians,
    }
end

local function spansAlong(
    layout: CanyonLayout.Layout,
    straightSpanMeters: number,
    bendSpanMeters: number
): { Span }
    local spans: { Span } = {}
    for _, segment in layout.segments do
        local spacing = if segment.curvaturePerMeter == 0 then straightSpanMeters else bendSpanMeters
        local count = math.max(1, math.ceil(segment.lengthMeters / spacing))
        local spanLength = segment.lengthMeters / count
        for index = 0, count - 1 do
            local startDistance = segment.startDistanceMeters + index * spanLength
            local centreDistance = startDistance + spanLength / 2
            local centre = CanyonLayout.pointAt(layout, centreDistance)
            table.insert(spans, {
                distanceMeters = centreDistance,
                x = centre.x,
                z = centre.z,
                headingRadians = centre.headingRadians,
                curvaturePerMeter = segment.curvaturePerMeter,
                lengthMeters = spanLength,
                startFloorMeters = CanyonLayout.pointAt(layout, startDistance).floorMeters,
                centreFloorMeters = centre.floorMeters,
                endFloorMeters = CanyonLayout.pointAt(layout, startDistance + spanLength).floorMeters,
            })
        end
    end
    return spans
end

local function spanPitchRadians(span: Span): number
    return math.atan((span.endFloorMeters - span.startFloorMeters) / span.lengthMeters)
end

local function topAtFraction(config: GeometryConfig, floorMeters: number, fraction: number): number
    return floorMeters + fraction * (config.plateauTopMeters - floorMeters)
end

local function baseOffsetMeters(config: GeometryConfig, fraction: number): number
    local tiers = config.tiers
    local previousFraction, previousOffset = 0, tiers[1].halfWidthMeters
    for index = 2, #tiers + 1 do
        local nextFraction, nextOffset = 1, config.rimHalfWidthMeters
        if index <= #tiers then
            nextFraction, nextOffset = tiers[index].startHeightFraction, tiers[index].halfWidthMeters
        end
        if fraction <= nextFraction then
            local progress = (fraction - previousFraction) / (nextFraction - previousFraction)
            return previousOffset + (nextOffset - previousOffset) * progress
        end
        previousFraction, previousOffset = nextFraction, nextOffset
    end
    return previousOffset
end

local function largestOffsetMeters(config: GeometryConfig, fraction: number): number
    return baseOffsetMeters(config, fraction) + config.bulgeAmplitudeMeters
end

local function coreTopFractions(config: GeometryConfig): { number }
    local fractions = {}
    for index = 2, #config.tiers do
        table.insert(fractions, config.tiers[index].startHeightFraction)
    end
    table.insert(fractions, 1)
    return fractions
end

local function coreBandIndex(topFractions: { number }, upperFraction: number): number
    for index, topFraction in topFractions do
        if upperFraction <= topFraction + 1e-9 then
            return index
        end
    end
    return #topFractions
end

local function sagittaMeters(config: GeometryConfig, span: Span, side: number): number
    local halfExtent = (span.lengthMeters + config.spanOverlapMeters) / 2
    return math.max(0, side * span.curvaturePerMeter) * halfExtent * halfExtent / 2
end

local function coveringLengthMeters(
    config: GeometryConfig,
    span: Span,
    firstLateralMeters: number,
    secondLateralMeters: number
): number
    local curvature = span.curvaturePerMeter
    local radiusScale =
        math.max(math.abs(1 - curvature * firstLateralMeters), math.abs(1 - curvature * secondLateralMeters))
    return span.lengthMeters * radiusScale + config.spanOverlapMeters
end

local function cellKey(column: number, row: number): string
    return column .. ":" .. row
end

local function newClearanceGrid(layout: CanyonLayout.Layout, config: GeometryConfig): ClearanceGrid
    local cellSize = config.tiers[#config.tiers].halfWidthMeters + config.rimWidthMeters
    local cells: { [string]: { CanyonLayout.PathPoint } } = {}
    for _, point in CanyonLayout.sample(layout, config.clearanceSampleSpacingMeters) do
        local key = cellKey(math.floor(point.x / cellSize), math.floor(point.z / cellSize))
        local bucket = cells[key]
        if bucket == nil then
            bucket = {}
            cells[key] = bucket
        end
        table.insert(bucket, point)
    end
    return { cellSizeMeters = cellSize, cells = cells }
end

local function nearbyPoints(
    grid: ClearanceGrid,
    x: number,
    z: number,
    radiusMeters: number
): { CanyonLayout.PathPoint }
    local found: { CanyonLayout.PathPoint } = {}
    local size = grid.cellSizeMeters
    for column = math.floor((x - radiusMeters) / size), math.floor((x + radiusMeters) / size) do
        for row = math.floor((z - radiusMeters) / size), math.floor((z + radiusMeters) / size) do
            local bucket = grid.cells[cellKey(column, row)]
            if bucket then
                table.move(bucket, 1, #bucket, #found + 1, found)
            end
        end
    end
    return found
end

local function clearedOuterMeters(
    grid: ClearanceGrid,
    config: GeometryConfig,
    span: Span,
    side: number,
    lengthMeters: number,
    outerMeters: number
): number
    local canyonHalfWidth = config.tiers[#config.tiers].halfWidthMeters
    local discRadius = canyonHalfWidth + config.clearanceSampleSpacingMeters / 2
    local ownPassLateralLimit = OWN_PASS_LATERAL_FACTOR * canyonHalfWidth
    local lookX, lookZ = math.cos(span.headingRadians), math.sin(span.headingRadians)
    local searchRadius = lengthMeters / 2 + outerMeters + discRadius
    local cleared = outerMeters
    for _, point in nearbyPoints(grid, span.x, span.z, searchRadius) do
        local offsetX, offsetZ = point.x - span.x, point.z - span.z
        local along = offsetX * lookX + offsetZ * lookZ
        local lateral = side * (offsetZ * lookX - offsetX * lookZ)
        local beyondEnd = math.max(0, math.abs(along) - lengthMeters / 2)
        if lateral > ownPassLateralLimit and beyondEnd < discRadius then
            cleared = math.min(cleared, lateral - math.sqrt(discRadius * discRadius - beyondEnd * beyondEnd))
        end
    end
    return cleared
end

local function spanBox(
    config: GeometryConfig,
    span: Span,
    lateralCentreMeters: number,
    widthMeters: number,
    lengthMeters: number,
    startTopMeters: number,
    endTopMeters: number,
    surface: Surface
): Box
    local heading = span.headingRadians
    local pitch = math.atan((endTopMeters - startTopMeters) / span.lengthMeters)
    local topMeters = (startTopMeters + endTopMeters) / 2
    return {
        centreX = span.x - math.sin(heading) * lateralCentreMeters,
        centreY = (topMeters - config.burialDepthMeters) / 2,
        centreZ = span.z + math.cos(heading) * lateralCentreMeters,
        widthMeters = widthMeters,
        heightMeters = (topMeters + config.burialDepthMeters) * math.cos(pitch),
        lengthMeters = lengthMeters / math.cos(pitch),
        headingRadians = heading,
        pitchRadians = pitch,
        rollRadians = 0,
        surface = surface,
        shape = "Block",
        color = config.surfaceColors[surface],
    }
end

local function appendFloorAndCore(
    boxes: { Box },
    grid: ClearanceGrid,
    config: GeometryConfig,
    span: Span,
    topFractions: { number }
)
    local floorHalfWidth = config.tiers[1].halfWidthMeters
        + config.bulgeAmplitudeMeters
        + config.floorUnderWallMeters
    table.insert(
        boxes,
        spanBox(
            config,
            span,
            0,
            2 * floorHalfWidth,
            coveringLengthMeters(config, span, -floorHalfWidth, floorHalfWidth),
            span.startFloorMeters,
            span.endFloorMeters,
            "Floor"
        )
    )
    local outerLimit = config.tiers[#config.tiers].halfWidthMeters + config.rimWidthMeters
    for _, side in { -1, 1 } do
        local sag = sagittaMeters(config, span, side)
        for _, topFraction in topFractions do
            local inner = largestOffsetMeters(config, topFraction) + sag
            local length = coveringLengthMeters(config, span, side * inner, side * outerLimit)
            local outer = clearedOuterMeters(grid, config, span, side, length, outerLimit)
            if outer > inner then
                table.insert(
                    boxes,
                    spanBox(
                        config,
                        span,
                        side * (inner + outer) / 2,
                        outer - inner,
                        length,
                        topAtFraction(config, span.startFloorMeters, topFraction),
                        topAtFraction(config, span.endFloorMeters, topFraction),
                        "Core"
                    )
                )
            end
        end
    end
end

local function rockProfile(config: GeometryConfig, span: Span, side: number, pitch: number): { ProfilePoint }
    local depthMeters = config.plateauTopMeters - span.centreFloorMeters
    local sag = sagittaMeters(config, span, side)
    local profile: { ProfilePoint } = {}
    local previousLateral = 0
    for _, fraction in config.profileHeightFractions do
        local heightAboveFloor = fraction * depthMeters
        local noise = ValueNoise.sample(
            config.noiseSeed + side,
            span.distanceMeters / config.noiseWavelengthAlongMeters,
            heightAboveFloor / config.noiseWavelengthUpMeters
        )
        local lateral = baseOffsetMeters(config, fraction)
            + sag
            + config.bulgeAmplitudeMeters * math.max(0, noise)
        previousLateral = math.max(previousLateral, lateral)
        table.insert(profile, {
            lateralMeters = previousLateral,
            verticalMeters = heightAboveFloor / math.cos(pitch),
        })
    end
    return profile
end

local function spanFrame(span: Span, pitch: number): (Vec3.Vec3, Vec3.Vec3, Vec3.Vec3)
    local cosHeading, sinHeading = math.cos(span.headingRadians), math.sin(span.headingRadians)
    local origin = Vec3.new(span.x, span.centreFloorMeters, span.z)
    local right = Vec3.new(-sinHeading, 0, cosHeading)
    local up = Vec3.new(-cosHeading * math.sin(pitch), math.cos(pitch), -sinHeading * math.sin(pitch))
    return origin, right, up
end

local function chordsOf(
    config: GeometryConfig,
    profile: { ProfilePoint },
    topFractions: { number },
    sagMeters: number
): { Chord }
    local fractions = config.profileHeightFractions
    local chords: { Chord } = {}
    for index = 1, #profile - 1 do
        local lower, upper = profile[index], profile[index + 1]
        local lateralChange = upper.lateralMeters - lower.lateralMeters
        local verticalChange = upper.verticalMeters - lower.verticalMeters
        local length = math.sqrt(lateralChange * lateralChange + verticalChange * verticalChange)
        local bandTop = topFractions[coreBandIndex(topFractions, fractions[index + 1])]
        local coreInner = largestOffsetMeters(config, bandTop) + sagMeters
        local verticalComponent = verticalChange / length
        table.insert(chords, {
            lower = lower,
            upper = upper,
            lengthMeters = length,
            lateralComponent = lateralChange / length,
            verticalComponent = verticalComponent,
            leanRadians = math.atan2(lateralChange, verticalChange),
            thicknessMeters = (coreInner - lower.lateralMeters + config.slabBackOverlapMeters)
                * verticalComponent,
        })
    end
    return chords
end

local function upperOverlapMeters(
    config: GeometryConfig,
    chords: { Chord },
    index: number,
    topVerticalMeters: number
): number
    if index == #chords then
        return 0
    end
    local chord = chords[index]
    local convexity = chord.leanRadians - chords[index + 1].leanRadians
    local overlap = config.coreOverlapMeters
    if convexity > 0 then
        overlap += chord.thicknessMeters * math.tan(convexity)
    end
    local headroom = (topVerticalMeters - chord.upper.verticalMeters) / chord.verticalComponent
    return math.min(overlap, math.max(0, headroom))
end

local function strataColor(config: GeometryConfig, span: Span, side: number, heightMeters: number): Color
    local band =
        math.clamp(math.floor(heightMeters / config.strataThicknessMeters) + 1, 1, #config.strataColors)
    local base = config.strataColors[band]
    local noise = ValueNoise.sample(
        config.shadeNoiseSeed + side,
        span.distanceMeters / config.noiseWavelengthAlongMeters,
        heightMeters / config.noiseWavelengthUpMeters
    )
    local scale = 1 + config.shadeVariationFraction * noise
    return {
        red = math.clamp(math.round(base.red * scale), 0, 255),
        green = math.clamp(math.round(base.green * scale), 0, 255),
        blue = math.clamp(math.round(base.blue * scale), 0, 255),
    }
end

local function slabBox(
    config: GeometryConfig,
    span: Span,
    side: number,
    pitch: number,
    chord: Chord,
    overlapBelowMeters: number,
    overlapAboveMeters: number
): Box
    local origin, right, up = spanFrame(span, pitch)
    local chordLateral, chordVertical = chord.lateralComponent, chord.verticalComponent
    local outwardLeaning = Vec3.sub(Vec3.scale(right, side * chordVertical), Vec3.scale(up, chordLateral))
    local chordDirection = Vec3.add(Vec3.scale(right, side * chordLateral), Vec3.scale(up, chordVertical))
    local middleLateral = (chord.lower.lateralMeters + chord.upper.lateralMeters) / 2
    local middleVertical = (chord.lower.verticalMeters + chord.upper.verticalMeters) / 2
    local centre =
        Vec3.add(origin, Vec3.add(Vec3.scale(right, side * middleLateral), Vec3.scale(up, middleVertical)))
    centre = Vec3.add(centre, Vec3.scale(outwardLeaning, chord.thicknessMeters / 2))
    centre = Vec3.add(centre, Vec3.scale(chordDirection, (overlapAboveMeters - overlapBelowMeters) / 2))
    local backLateral = chord.upper.lateralMeters + chord.thicknessMeters / chordVertical
    return {
        centreX = centre.x,
        centreY = centre.y,
        centreZ = centre.z,
        widthMeters = chord.thicknessMeters,
        heightMeters = chord.lengthMeters + overlapBelowMeters + overlapAboveMeters,
        lengthMeters = coveringLengthMeters(
            config,
            span,
            side * chord.lower.lateralMeters,
            side * backLateral
        ),
        headingRadians = span.headingRadians,
        pitchRadians = pitch,
        rollRadians = math.atan2(-chordLateral, side * chordVertical),
        surface = "Rock",
        shape = "Block",
        color = strataColor(config, span, side, centre.y),
    }
end

local function headingWithTallFaceAwayFromCanyon(span: Span, side: number): number
    return span.headingRadians + (if side < 0 then math.pi else 0)
end

local function rimLipBox(config: GeometryConfig, span: Span, side: number, rimLateralMeters: number): Box
    local width = config.rimLipWidthMeters
    local height = config.rimLipHeightMeters
    local cosHeading, sinHeading = math.cos(span.headingRadians), math.sin(span.headingRadians)
    local lateral = side * (rimLateralMeters + width / 2)
    return {
        centreX = span.x - sinHeading * lateral,
        centreY = config.plateauTopMeters - config.rimLipEmbedMeters + height / 2,
        centreZ = span.z + cosHeading * lateral,
        widthMeters = width,
        heightMeters = height,
        lengthMeters = coveringLengthMeters(
            config,
            span,
            side * rimLateralMeters,
            side * (rimLateralMeters + width)
        ),
        headingRadians = headingWithTallFaceAwayFromCanyon(span, side),
        pitchRadians = 0,
        rollRadians = 0,
        surface = "Rock",
        shape = "Wedge",
        color = config.strataColors[#config.strataColors],
    }
end

local function appendRock(boxes: { Box }, config: GeometryConfig, span: Span, topFractions: { number })
    local pitch = spanPitchRadians(span)
    local topVertical = (config.plateauTopMeters - span.centreFloorMeters) / math.cos(pitch)
    for _, side in { -1, 1 } do
        local chords = chordsOf(
            config,
            rockProfile(config, span, side, pitch),
            topFractions,
            sagittaMeters(config, span, side)
        )
        for index, chord in chords do
            local overlapBelow = if index > 1 then config.coreOverlapMeters else 0
            local overlapAbove = upperOverlapMeters(config, chords, index, topVertical)
            table.insert(boxes, slabBox(config, span, side, pitch, chord, overlapBelow, overlapAbove))
        end
        table.insert(boxes, rimLipBox(config, span, side, chords[#chords].upper.lateralMeters))
    end
end

local function appendGround(boxes: { Box }, config: GeometryConfig)
    local tile = config.groundTileSizeMeters
    local tilesPerSide = math.ceil(2 * config.groundHalfExtentMeters / tile)
    local firstCentre = -config.groundHalfExtentMeters + tile / 2
    for column = 0, tilesPerSide - 1 do
        for row = 0, tilesPerSide - 1 do
            table.insert(boxes, {
                centreX = firstCentre + column * tile,
                centreY = -config.groundThicknessMeters / 2,
                centreZ = firstCentre + row * tile,
                widthMeters = tile,
                heightMeters = config.groundThicknessMeters,
                lengthMeters = tile,
                headingRadians = 0,
                pitchRadians = 0,
                rollRadians = 0,
                surface = "Ground",
                shape = "Block",
                color = config.surfaceColors.Ground,
            })
        end
    end
end

function CanyonGeometry.boxes(layout: CanyonLayout.Layout, config: GeometryConfig): { Box }
    local boxes: { Box } = {}
    local topFractions = coreTopFractions(config)
    appendGround(boxes, config)
    local grid = newClearanceGrid(layout, config)
    for _, span in spansAlong(layout, config.coreStraightSpanMeters, config.bendSpanMeters) do
        appendFloorAndCore(boxes, grid, config, span, topFractions)
    end
    for _, span in spansAlong(layout, config.straightSpanMeters, config.bendSpanMeters) do
        appendRock(boxes, config, span, topFractions)
    end
    return boxes
end

return CanyonGeometry
