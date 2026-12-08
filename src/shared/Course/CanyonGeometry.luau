--!strict
local CanyonLayout = require("./CanyonLayout")

export type Surface = "Ground" | "Wall" | "Floor"

export type Box = {
    centreX: number,
    centreY: number,
    centreZ: number,
    widthMeters: number,
    heightMeters: number,
    lengthMeters: number,
    headingRadians: number,
    pitchRadians: number,
    surface: Surface,
}

export type Tier = { startHeightFraction: number, halfWidthMeters: number }

export type GeometryConfig = {
    tiers: { Tier },
    plateauTopMeters: number,
    rimWidthMeters: number,
    groundHalfExtentMeters: number,
    groundTileSizeMeters: number,
    groundThicknessMeters: number,
    burialDepthMeters: number,
    straightSpanMeters: number,
    bendSpanMeters: number,
    spanOverlapMeters: number,
    clearanceSampleSpacingMeters: number,
}

type Station = { x: number, z: number, floorMeters: number, headingRadians: number }

type Span = {
    middle: Station,
    lengthMeters: number,
    curvaturePerMeter: number,
    startFloorMeters: number,
    endFloorMeters: number,
}

type Band = { innerMeters: number, outerMeters: number, topFraction: number }

type ClearanceGrid = { cellSizeMeters: number, cells: { [string]: { CanyonLayout.PathPoint } } }

local OWN_PASS_LATERAL_FACTOR = 2

local CanyonGeometry = {}

local function stationAt(layout: CanyonLayout.Layout, distanceMeters: number): Station
    local point = CanyonLayout.pointAt(layout, distanceMeters)
    return { x = point.x, z = point.z, floorMeters = point.floorMeters, headingRadians = point.headingRadians }
end

local function spansAlong(layout: CanyonLayout.Layout, config: GeometryConfig): { Span }
    local spans: { Span } = {}
    for _, segment in layout.segments do
        local spacing = if segment.curvaturePerMeter == 0
            then config.straightSpanMeters
            else config.bendSpanMeters
        local count = math.max(1, math.ceil(segment.lengthMeters / spacing))
        local spanLength = segment.lengthMeters / count
        for index = 0, count - 1 do
            local startDistance = segment.startDistanceMeters + index * spanLength
            local endDistance = startDistance + spanLength
            table.insert(spans, {
                middle = stationAt(layout, (startDistance + endDistance) / 2),
                lengthMeters = spanLength,
                curvaturePerMeter = segment.curvaturePerMeter,
                startFloorMeters = stationAt(layout, startDistance).floorMeters,
                endFloorMeters = stationAt(layout, endDistance).floorMeters,
            })
        end
    end
    return spans
end

local function wallBands(config: GeometryConfig): { Band }
    local bands: { Band } = {}
    local tiers = config.tiers
    for index = 1, #tiers do
        local nextTier = tiers[index + 1]
        local outer = if nextTier
            then nextTier.halfWidthMeters
            else tiers[index].halfWidthMeters + config.rimWidthMeters
        table.insert(bands, {
            innerMeters = tiers[index].halfWidthMeters,
            outerMeters = outer,
            topFraction = if nextTier then nextTier.startHeightFraction else 1,
        })
    end
    return bands
end

local function topAtFraction(config: GeometryConfig, floorMeters: number, fraction: number): number
    return floorMeters + fraction * (config.plateauTopMeters - floorMeters)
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
    local heading = span.middle.headingRadians
    local lookX, lookZ = math.cos(heading), math.sin(heading)
    local searchRadius = lengthMeters / 2 + outerMeters + discRadius
    local cleared = outerMeters
    for _, point in nearbyPoints(grid, span.middle.x, span.middle.z, searchRadius) do
        local offsetX, offsetZ = point.x - span.middle.x, point.z - span.middle.z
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
    local heading = span.middle.headingRadians
    local pitch = math.atan((endTopMeters - startTopMeters) / span.lengthMeters)
    local topMeters = (startTopMeters + endTopMeters) / 2
    return {
        centreX = span.middle.x - math.sin(heading) * lateralCentreMeters,
        centreY = (topMeters - config.burialDepthMeters) / 2,
        centreZ = span.middle.z + math.cos(heading) * lateralCentreMeters,
        widthMeters = widthMeters,
        heightMeters = (topMeters + config.burialDepthMeters) * math.cos(pitch),
        lengthMeters = lengthMeters / math.cos(pitch),
        headingRadians = heading,
        pitchRadians = pitch,
        surface = surface,
    }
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

local function appendSpanBoxes(boxes: { Box }, grid: ClearanceGrid, config: GeometryConfig, span: Span)
    local floorHalfWidth = config.tiers[1].halfWidthMeters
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
    for _, band in wallBands(config) do
        for _, side in { -1, 1 } do
            local length =
                coveringLengthMeters(config, span, side * band.innerMeters, side * band.outerMeters)
            local outer = clearedOuterMeters(grid, config, span, side, length, band.outerMeters)
            if outer > band.innerMeters then
                table.insert(
                    boxes,
                    spanBox(
                        config,
                        span,
                        side * (band.innerMeters + outer) / 2,
                        outer - band.innerMeters,
                        length,
                        topAtFraction(config, span.startFloorMeters, band.topFraction),
                        topAtFraction(config, span.endFloorMeters, band.topFraction),
                        "Wall"
                    )
                )
            end
        end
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
                surface = "Ground",
            })
        end
    end
end

function CanyonGeometry.boxes(layout: CanyonLayout.Layout, config: GeometryConfig): { Box }
    local boxes: { Box } = {}
    appendGround(boxes, config)
    local grid = newClearanceGrid(layout, config)
    for _, span in spansAlong(layout, config) do
        appendSpanBoxes(boxes, grid, config, span)
    end
    return boxes
end

return CanyonGeometry
