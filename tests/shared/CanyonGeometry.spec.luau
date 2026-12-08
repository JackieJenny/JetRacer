--!strict
local CanyonConfig = require("../../src/shared/Course/CanyonConfig")
local CanyonGeometry = require("../../src/shared/Course/CanyonGeometry")
local CanyonLayout = require("../../src/shared/Course/CanyonLayout")
local TestKit = require("../TestKit")

local PROBE_SPACING_METERS = 10
local LATERAL_CLEARANCE_METERS = 0.5
local VERTICAL_CLEARANCE_METERS = 1
local SOLID_DEPTH_METERS = 3
local GRID_CELL_METERS = 200
local MAX_BOX_COUNT = 8000
local MAX_PART_SIZE_STUDS = 2048
local RIM_PROBE_INSET_METERS = 30
local HAIRPIN_STRAIGHT_METERS = 2000
local HAIRPIN_SEPARATION_METERS = 700
local HAIRPIN_FLOOR_METERS = 30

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

local function buildGrid(boxes: { CanyonGeometry.Box }): BoxGrid
    local grid: BoxGrid = {}
    for _, box in boxes do
        local radius = math.sqrt(box.widthMeters * box.widthMeters + box.lengthMeters * box.lengthMeters) / 2
        local firstColumn, lastColumn = cellRange(box.centreX, radius)
        local firstRow, lastRow = cellRange(box.centreZ, radius)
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

local function contains(box: CanyonGeometry.Box, probe: Probe): boolean
    local cosHeading, sinHeading = math.cos(box.headingRadians), math.sin(box.headingRadians)
    local cosPitch, sinPitch = math.cos(box.pitchRadians), math.sin(box.pitchRadians)
    local dx, dy, dz = probe.x - box.centreX, probe.y - box.centreY, probe.z - box.centreZ
    local along = dx * cosHeading * cosPitch + dy * sinPitch + dz * sinHeading * cosPitch
    local across = -dx * sinHeading + dz * cosHeading
    local up = -dx * cosHeading * sinPitch + dy * cosPitch - dz * sinHeading * sinPitch
    return math.abs(along) <= box.lengthMeters / 2
        and math.abs(across) <= box.widthMeters / 2
        and math.abs(up) <= box.heightMeters / 2
end

local function isSolid(grid: BoxGrid, probe: Probe): boolean
    local column = math.floor(probe.x / GRID_CELL_METERS)
    local row = math.floor(probe.z / GRID_CELL_METERS)
    for _, box in grid[cellKey(column, row)] or {} do
        if box.surface ~= "Ground" and contains(box, probe) then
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

local function tierBottomMeters(station: CanyonLayout.PathPoint, tier: CanyonGeometry.Tier): number
    return station.floorMeters + tier.startHeightFraction * (geometry.plateauTopMeters - station.floorMeters)
end

local function openProbes(station: CanyonLayout.PathPoint): { Probe }
    local probes =
        { probeAt(station, 0, station.floorMeters + VERTICAL_CLEARANCE_METERS, "centre above floor") }
    for index, tier in tiers do
        for _, side in { -1, 1 } do
            local lateral = side * (tier.halfWidthMeters - LATERAL_CLEARANCE_METERS)
            local height = tierBottomMeters(station, tier) + VERTICAL_CLEARANCE_METERS
            local label = string.format("tier %d edge on side %d", index, side)
            table.insert(probes, probeAt(station, lateral, height, label))
        end
    end
    return probes
end

local function solidProbes(station: CanyonLayout.PathPoint): { Probe }
    local probes = { probeAt(station, 0, station.floorMeters - SOLID_DEPTH_METERS, "under the floor") }
    for index = 1, #tiers do
        local nextTier = tiers[index + 1]
        for _, side in { -1, 1 } do
            local lateral, top
            if nextTier then
                lateral = (tiers[index].halfWidthMeters + nextTier.halfWidthMeters) / 2
                top = tierBottomMeters(station, nextTier)
            else
                lateral = tiers[index].halfWidthMeters + RIM_PROBE_INSET_METERS
                top = geometry.plateauTopMeters
            end
            local label = string.format("inside tier %d wall on side %d", index, side)
            table.insert(probes, probeAt(station, side * lateral, top - SOLID_DEPTH_METERS, label))
        end
    end
    return probes
end

local function expectOpenCanyonAndSolidWalls(layout: CanyonLayout.Layout, grid: BoxGrid)
    for _, station in CanyonLayout.sample(layout, PROBE_SPACING_METERS) do
        for _, probe in openProbes(station) do
            TestKit.expectTrue(not isSolid(grid, probe), probe.label .. " is open air")
        end
        for _, probe in solidProbes(station) do
            TestKit.expectTrue(isSolid(grid, probe), probe.label .. " is solid")
        end
    end
end

local function hairpinSegment(
    startDistanceMeters: number,
    startX: number,
    startZ: number,
    headingRadians: number,
    lengthMeters: number,
    curvaturePerMeter: number
): CanyonLayout.Segment
    return {
        startDistanceMeters = startDistanceMeters,
        lengthMeters = lengthMeters,
        startX = startX,
        startZ = startZ,
        startHeadingRadians = headingRadians,
        curvaturePerMeter = curvaturePerMeter,
        loadFactor = nil,
        startFloorMeters = HAIRPIN_FLOOR_METERS,
        endFloorMeters = HAIRPIN_FLOOR_METERS,
    }
end

local function hairpinLayout(): CanyonLayout.Layout
    local straight = HAIRPIN_STRAIGHT_METERS
    local radius = HAIRPIN_SEPARATION_METERS / 2
    local bend = math.pi * radius
    return {
        segments = {
            hairpinSegment(0, 0, 0, 0, straight, 0),
            hairpinSegment(straight, straight, 0, 0, bend, 1 / radius),
            hairpinSegment(straight + bend, straight, 2 * radius, math.pi, straight, 0),
        },
        lengthMeters = 2 * straight + bend,
    }
end

TestKit.test("the course is open inside the canyon and solid in the floor and every tier wall", function()
    expectOpenCanyonAndSolidWalls(courseLayout, buildGrid(courseBoxes))
end)

TestKit.test(
    "two passes 700 m apart share one plateau without either rim filling the other canyon",
    function()
        local hairpin = hairpinLayout()
        local grid = buildGrid(CanyonGeometry.boxes(hairpin, geometry))
        expectOpenCanyonAndSolidWalls(hairpin, grid)
        local midStraight = CanyonLayout.pointAt(hairpin, HAIRPIN_STRAIGHT_METERS / 2)
        local plateauHeight = geometry.plateauTopMeters - SOLID_DEPTH_METERS
        local between =
            probeAt(midStraight, HAIRPIN_SEPARATION_METERS / 2, plateauHeight, "plateau between passes")
        TestKit.expectTrue(isSolid(grid, between), between.label .. " is solid")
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
