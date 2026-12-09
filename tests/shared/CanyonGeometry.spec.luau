--!strict
local CanyonConfig = require("../../src/shared/Course/CanyonConfig")
local CanyonGeometry = require("../../src/shared/Course/CanyonGeometry")
local CanyonLayout = require("../../src/shared/Course/CanyonLayout")
local TestKit = require("../TestKit")
local Vec3 = require("../../src/shared/Math/Vec3")

local CORRIDOR_PROBE_SPACING_METERS = 10
local WATERTIGHT_PROBE_SPACING_METERS = 40
local WATERTIGHT_LATERAL_STEP_METERS = 2
local WATERTIGHT_DEPTH_BEHIND_TIER_METERS = 60
local LATERAL_TOLERANCE_METERS = 0.5
local LOW_ROCK_HEIGHT_METERS = 100
local HIGH_ROCK_HEIGHT_METERS = 220
local VERTICAL_TOLERANCE_METERS = 1
local STEP_PROBE_HEIGHT_METERS = 1.5
local HEIGHT_FRACTIONS = { 0.05, 0.15, 0.3, 0.5, 0.65, 0.85, 0.95 }
local GRID_CELL_METERS = 100
local MAX_BOX_COUNT = 30000
local MAX_PART_SIZE_STUDS = 2048
local PLATEAU_PROBE_DEPTH_METERS = 3
local HAIRPIN_STRAIGHT_METERS = 2000
local HAIRPIN_SEPARATION_METERS = 700
local HAIRPIN_FLOOR_METERS = 30
local CLIMB_LENGTH_METERS = 3000
local CLIMB_START_FLOOR_METERS = 10
local CLIMB_END_FLOOR_METERS = 130
local AXES_TOLERANCE = 1e-12
local FLOOR_EDGE_PROBE_MARGIN_METERS = 10
local WALL_BASE_SEARCH_STEP_METERS = 0.5

type Probe = { x: number, y: number, z: number, label: string }
type BoxGrid = { [string]: { CanyonGeometry.Box } }

local geometry = CanyonConfig.geometry
local tiers = geometry.tiers
local courseLayout = CanyonLayout.generate(CanyonConfig.layout)
local courseBoxes = CanyonGeometry.boxes(courseLayout, geometry)

local function cellKey(column: number, row: number): string
    return column .. ":" .. row
end

local function cellRange(centre: number, radius: number): (number, number)
    return math.floor((centre - radius) / GRID_CELL_METERS), math.floor((centre + radius) / GRID_CELL_METERS)
end

local function horizontalHalfExtent(box: CanyonGeometry.Box, pick: (Vec3.Vec3) -> number): number
    local axes = CanyonGeometry.axes(box)
    return math.abs(pick(axes.right)) * box.widthMeters / 2
        + math.abs(pick(axes.up)) * box.heightMeters / 2
        + math.abs(pick(axes.look)) * box.lengthMeters / 2
end

local function buildGrid(boxes: { CanyonGeometry.Box }): BoxGrid
    local grid: BoxGrid = {}
    for _, box in boxes do
        local firstColumn, lastColumn = cellRange(
            box.centreX,
            horizontalHalfExtent(box, function(axis)
                return axis.x
            end)
        )
        local firstRow, lastRow = cellRange(
            box.centreZ,
            horizontalHalfExtent(box, function(axis)
                return axis.z
            end)
        )
        for column = firstColumn, lastColumn do
            for row = firstRow, lastRow do
                local key = cellKey(column, row)
                local bucket = grid[key] or {}
                grid[key] = bucket
                table.insert(bucket, box)
            end
        end
    end
    return grid
end

local axesByBox: { [CanyonGeometry.Box]: CanyonGeometry.BoxAxes } = {}

local function cachedAxes(box: CanyonGeometry.Box): CanyonGeometry.BoxAxes
    local axes = axesByBox[box]
    if axes == nil then
        axes = CanyonGeometry.axes(box)
        axesByBox[box] = axes
    end
    return axes
end

local function contains(box: CanyonGeometry.Box, probe: Probe): boolean
    local axes = cachedAxes(box)
    local offset = Vec3.new(probe.x - box.centreX, probe.y - box.centreY, probe.z - box.centreZ)
    return math.abs(Vec3.dot(offset, axes.look)) <= box.lengthMeters / 2
        and math.abs(Vec3.dot(offset, axes.right)) <= box.widthMeters / 2
        and math.abs(Vec3.dot(offset, axes.up)) <= box.heightMeters / 2
end

local function isSolid(grid: BoxGrid, probe: Probe, countWedges: boolean): boolean
    local column = math.floor(probe.x / GRID_CELL_METERS)
    local row = math.floor(probe.z / GRID_CELL_METERS)
    for _, box in grid[cellKey(column, row)] or {} do
        local counts = box.surface ~= "Ground" and (countWedges or box.shape == "Block")
        if counts and contains(box, probe) then
            return true
        end
    end
    return false
end

local function probeAt(
    station: CanyonLayout.PathPoint,
    lateralMeters: number,
    y: number,
    label: string
): Probe
    return {
        x = station.x - math.sin(station.headingRadians) * lateralMeters,
        y = y,
        z = station.z + math.cos(station.headingRadians) * lateralMeters,
        label = string.format("%s at %.0f m along the course", label, station.distanceMeters),
    }
end

local function corridorHalfWidthMeters(heightFraction: number): number
    local halfWidth = tiers[1].halfWidthMeters
    for _, tier in tiers do
        if tier.startHeightFraction <= heightFraction then
            halfWidth = tier.halfWidthMeters
        end
    end
    return halfWidth
end

local function narrowestCorridorHalfWidthMeters(heightAboveFloorMeters: number, depthMeters: number): number
    local lowestHeight = math.max(0, heightAboveFloorMeters - VERTICAL_TOLERANCE_METERS)
    return corridorHalfWidthMeters(lowestHeight / depthMeters)
end

local function probeHeightsAboveFloor(depthMeters: number): { number }
    local heights = {}
    for _, fraction in HEIGHT_FRACTIONS do
        table.insert(heights, fraction * depthMeters)
    end
    for _, tier in tiers do
        if tier.startHeightFraction > 0 then
            table.insert(heights, tier.startHeightFraction * depthMeters + STEP_PROBE_HEIGHT_METERS)
        end
    end
    return heights
end

local function expectCorridorOpen(layout: CanyonLayout.Layout, grid: BoxGrid)
    for _, station in CanyonLayout.sample(layout, CORRIDOR_PROBE_SPACING_METERS) do
        local depth = geometry.plateauTopMeters - station.floorMeters
        for _, height in probeHeightsAboveFloor(depth) do
            local halfWidth = narrowestCorridorHalfWidthMeters(height, depth)
            for _, side in { -1, 1 } do
                local lateral = side * (halfWidth - LATERAL_TOLERANCE_METERS)
                local probe = probeAt(
                    station,
                    lateral,
                    station.floorMeters + height,
                    string.format("corridor edge on side %d at %.1f m", side, height)
                )
                TestKit.expectTrue(not isSolid(grid, probe, true), probe.label .. " is open air")
            end
        end
    end
end

local function isWater(grid: BoxGrid, probe: Probe): boolean
    local column = math.floor(probe.x / GRID_CELL_METERS)
    local row = math.floor(probe.z / GRID_CELL_METERS)
    for _, box in grid[cellKey(column, row)] or {} do
        if box.surface == "Floor" and contains(box, probe) then
            return true
        end
    end
    return false
end

local function wallBaseLateralMeters(grid: BoxGrid, station: CanyonLayout.PathPoint, side: number): number
    local reachMeters = tiers[1].halfWidthMeters
        + geometry.bulgeAmplitudeMeters
        + FLOOR_EDGE_PROBE_MARGIN_METERS
    for lateral = tiers[1].halfWidthMeters - LATERAL_TOLERANCE_METERS, reachMeters, WALL_BASE_SEARCH_STEP_METERS do
        local probe = probeAt(
            station,
            side * lateral,
            station.floorMeters + VERTICAL_TOLERANCE_METERS,
            "wall base search"
        )
        if isSolid(grid, probe, false) then
            return lateral
        end
    end
    return reachMeters
end

local function expectFloorMeetsWalls(layout: CanyonLayout.Layout, grid: BoxGrid)
    for _, station in CanyonLayout.sample(layout, WATERTIGHT_PROBE_SPACING_METERS) do
        for _, side in { -1, 1 } do
            local wallBase = wallBaseLateralMeters(grid, station, side)
            for lateral = 0, wallBase + WATERTIGHT_LATERAL_STEP_METERS, WATERTIGHT_LATERAL_STEP_METERS do
                local probe = probeAt(
                    station,
                    side * lateral,
                    station.floorMeters - VERTICAL_TOLERANCE_METERS,
                    string.format(
                        "under the water on side %d at %.1f m across (wall base at %.1f m)",
                        side,
                        lateral,
                        wallBase
                    )
                )
                TestKit.expectTrue(
                    isWater(grid, probe),
                    probe.label .. " is not water: a gap shows before the wall"
                )
            end
        end
    end
end

local function expectWatertight(layout: CanyonLayout.Layout, grid: BoxGrid)
    local outermost = tiers[#tiers].halfWidthMeters + WATERTIGHT_DEPTH_BEHIND_TIER_METERS
    for _, station in CanyonLayout.sample(layout, WATERTIGHT_PROBE_SPACING_METERS) do
        local depth = geometry.plateauTopMeters - station.floorMeters
        for _, fraction in HEIGHT_FRACTIONS do
            local height = fraction * depth
            local start = corridorHalfWidthMeters(fraction)
            for _, side in { -1, 1 } do
                local reachedRock = false
                for lateral = start, outermost, WATERTIGHT_LATERAL_STEP_METERS do
                    local probe = probeAt(
                        station,
                        side * lateral,
                        station.floorMeters + height,
                        string.format(
                            "behind the surface on side %d at %.1f m up and %.1f m across",
                            side,
                            height,
                            lateral
                        )
                    )
                    local solid = isSolid(grid, probe, false)
                    TestKit.expectTrue(solid or not reachedRock, probe.label .. " has a gap")
                    reachedRock = reachedRock or solid
                end
            end
        end
    end
end

local function plainSegment(
    startDistanceMeters: number,
    startX: number,
    startZ: number,
    headingRadians: number,
    lengthMeters: number,
    curvaturePerMeter: number,
    startFloorMeters: number,
    endFloorMeters: number
): CanyonLayout.Segment
    return {
        startDistanceMeters = startDistanceMeters,
        lengthMeters = lengthMeters,
        startX = startX,
        startZ = startZ,
        startHeadingRadians = headingRadians,
        curvaturePerMeter = curvaturePerMeter,
        loadFactor = nil,
        startFloorMeters = startFloorMeters,
        endFloorMeters = endFloorMeters,
    }
end

local function hairpinLayout(): CanyonLayout.Layout
    local straight = HAIRPIN_STRAIGHT_METERS
    local radius = HAIRPIN_SEPARATION_METERS / 2
    local bend = math.pi * radius
    local floor = HAIRPIN_FLOOR_METERS
    return {
        segments = {
            plainSegment(0, 0, 0, 0, straight, 0, floor, floor),
            plainSegment(straight, straight, 0, 0, bend, 1 / radius, floor, floor),
            plainSegment(straight + bend, straight, 2 * radius, math.pi, straight, 0, floor, floor),
        },
        lengthMeters = 2 * straight + bend,
    }
end

local function climbLayout(): CanyonLayout.Layout
    return {
        segments = {
            plainSegment(
                0,
                0,
                0,
                0,
                CLIMB_LENGTH_METERS,
                0,
                CLIMB_START_FLOOR_METERS,
                CLIMB_END_FLOOR_METERS
            ),
        },
        lengthMeters = CLIMB_LENGTH_METERS,
    }
end

local function expectVectorNear(actual: Vec3.Vec3, x: number, y: number, z: number)
    TestKit.expectNear(actual.x, x, AXES_TOLERANCE)
    TestKit.expectNear(actual.y, y, AXES_TOLERANCE)
    TestKit.expectNear(actual.z, z, AXES_TOLERANCE)
end

local function axesOf(
    headingRadians: number,
    pitchRadians: number,
    rollRadians: number
): CanyonGeometry.BoxAxes
    local box = table.clone(courseBoxes[1])
    box.headingRadians = headingRadians
    box.pitchRadians = pitchRadians
    box.rollRadians = rollRadians
    return CanyonGeometry.axes(box)
end

TestKit.test("box axes match hand-computed values for heading, pitch and roll", function()
    local level = axesOf(0, 0, 0)
    expectVectorNear(level.right, 0, 0, 1)
    expectVectorNear(level.up, 0, 1, 0)
    expectVectorNear(level.look, 1, 0, 0)
    local turned = axesOf(math.pi / 2, 0, 0)
    expectVectorNear(turned.right, -1, 0, 0)
    expectVectorNear(turned.look, 0, 0, 1)
    local climbing = axesOf(0, math.pi / 2, 0)
    expectVectorNear(climbing.look, 0, 1, 0)
    expectVectorNear(climbing.up, -1, 0, 0)
    local rolled = axesOf(0, 0, math.pi / 2)
    expectVectorNear(rolled.right, 0, 1, 0)
    expectVectorNear(rolled.up, 0, 0, -1)
    expectVectorNear(rolled.look, 1, 0, 0)
end)

TestKit.test("the corridor stays as wide as the stepped canyon along the whole course", function()
    expectCorridorOpen(courseLayout, buildGrid(courseBoxes))
end)

TestKit.test("the corridor stays open on a climb at the steepest allowed floor gradient", function()
    local climb = climbLayout()
    expectCorridorOpen(climb, buildGrid(CanyonGeometry.boxes(climb, geometry)))
end)

TestKit.test("the rock has no gap between the corridor and solid rock along the course", function()
    expectWatertight(courseLayout, buildGrid(courseBoxes))
end)

TestKit.test("the water meets the wall base with no hole along the course", function()
    expectFloorMeetsWalls(courseLayout, buildGrid(courseBoxes))
end)

TestKit.test(
    "two passes 700 m apart share one plateau without either rim filling the other canyon",
    function()
        local hairpin = hairpinLayout()
        local grid = buildGrid(CanyonGeometry.boxes(hairpin, geometry))
        expectCorridorOpen(hairpin, grid)
        expectWatertight(hairpin, grid)
        expectFloorMeetsWalls(hairpin, grid)
        local midStraight = CanyonLayout.pointAt(hairpin, HAIRPIN_STRAIGHT_METERS / 2)
        local plateauHeight = geometry.plateauTopMeters - PLATEAU_PROBE_DEPTH_METERS
        local between =
            probeAt(midStraight, HAIRPIN_SEPARATION_METERS / 2, plateauHeight, "plateau between passes")
        TestKit.expectTrue(isSolid(grid, between, false), between.label .. " is solid")
    end
)

TestKit.test("the grass ground covers the whole map area with its top at zero", function()
    local half = geometry.groundHalfExtentMeters
    local coveredSquareMeters = 0
    for _, box in courseBoxes do
        if box.surface == "Ground" then
            coveredSquareMeters += box.widthMeters * box.lengthMeters
            TestKit.expectNear(box.centreY + box.heightMeters / 2, 0, 1e-9)
        end
    end
    TestKit.expectNear(coveredSquareMeters, 4 * half * half, 1e-6)
end)

TestKit.test("every box is a valid Roblox part size and the course stays within its part budget", function()
    local count = #courseBoxes
    TestKit.expectTrue(
        count <= MAX_BOX_COUNT,
        string.format("%d boxes within budget %d", count, MAX_BOX_COUNT)
    )
    for _, box in courseBoxes do
        for _, size in { box.widthMeters, box.heightMeters, box.lengthMeters } do
            local label = string.format("box size %.3f is a valid part size", size)
            TestKit.expectTrue(size > 0 and size <= MAX_PART_SIZE_STUDS, label)
        end
    end
end)

local function brightness(color: CanyonGeometry.Color): number
    return color.red + color.green + color.blue
end

TestKit.test("the rock is banded in several colours that lighten with height", function()
    local distinct: { [string]: boolean } = {}
    local distinctCount = 0
    local lowTotal, lowCount, highTotal, highCount = 0, 0, 0, 0
    for _, box in courseBoxes do
        if box.surface == "Rock" and box.shape == "Block" then
            local key = string.format("%d,%d,%d", box.color.red, box.color.green, box.color.blue)
            if not distinct[key] then
                distinct[key] = true
                distinctCount += 1
            end
            if box.centreY < LOW_ROCK_HEIGHT_METERS then
                lowTotal += brightness(box.color)
                lowCount += 1
            elseif box.centreY > HIGH_ROCK_HEIGHT_METERS then
                highTotal += brightness(box.color)
                highCount += 1
            end
        end
    end
    TestKit.expectTrue(distinctCount >= 3, "at least three distinct rock colours")
    TestKit.expectTrue(lowCount > 0 and highCount > 0, "rock exists low and high")
    TestKit.expectTrue(highTotal / highCount > lowTotal / lowCount, "high rock is lighter than low rock")
end)

TestKit.test("each side of the rim has a wedge lip resting on the plateau", function()
    local lipCount = 0
    for _, box in courseBoxes do
        if box.surface == "Rock" and box.shape == "Wedge" then
            lipCount += 1
            TestKit.expectTrue(
                box.centreY - box.heightMeters / 2
                    >= geometry.plateauTopMeters - geometry.rimLipEmbedMeters - 1e-9,
                "the lip does not hang below the plateau top"
            )
            TestKit.expectTrue(
                box.centreY + box.heightMeters / 2
                    <= geometry.plateauTopMeters + geometry.rimLipHeightMeters + 1e-9,
                "the lip is no taller than configured"
            )
        end
    end
    TestKit.expectTrue(lipCount >= 2, "wedge lips exist")
end)

TestKit.test("the geometry is deterministic", function()
    local again = CanyonGeometry.boxes(CanyonLayout.generate(CanyonConfig.layout), geometry)
    TestKit.expectEqual(#again, #courseBoxes)
    for index, box in courseBoxes do
        local other = again[index]
        for _, key in
            {
                "centreX",
                "centreY",
                "centreZ",
                "widthMeters",
                "heightMeters",
                "lengthMeters",
                "headingRadians",
                "pitchRadians",
                "rollRadians",
            }
        do
            TestKit.expectEqual((other :: any)[key], (box :: any)[key])
        end
        TestKit.expectEqual(other.surface, box.surface)
        TestKit.expectEqual(other.shape, box.shape)
        TestKit.expectEqual(other.color.red, box.color.red)
        TestKit.expectEqual(other.color.green, box.color.green)
        TestKit.expectEqual(other.color.blue, box.color.blue)
    end
end)
