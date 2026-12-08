--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CanyonConfig = require(Shared.Course.CanyonConfig)
local CanyonLayout = require(Shared.Course.CanyonLayout)
local MapContract = require(Shared.MapContract)
local Units = require(Shared.Units)

local GROUND_TILE_SIZE_METERS = 2000
local GROUND_THICKNESS_METERS = 16
local GROUND_MATERIAL = Enum.Material.Grass
local WALL_MATERIAL = Enum.Material.Sandstone
local FLOOR_MATERIAL = Enum.Material.Sand
local FLOOR_LAYER_THICKNESS_METERS = 8
local CARVE_OVERSHOOT_ABOVE_PLATEAU_METERS = 40
local FILL_STATION_SPACING_METERS = 60
local CARVE_STATION_SPACING_METERS = 16
local STATION_OVERLAP_MARGIN = 1.25
local OPERATIONS_PER_YIELD = 40

type Station = { centreX: number, centreZ: number, floorMeters: number, lookX: number, lookZ: number }

local CanyonTerrain = {}

local terrain = workspace.Terrain
local operationsSinceYield = 0

local function yieldPeriodically()
    operationsSinceYield += 1
    if operationsSinceYield >= OPERATIONS_PER_YIELD then
        operationsSinceYield = 0
        task.wait()
    end
end

local function fillBox(
    station: Station,
    halfWidthMeters: number,
    bottomMeters: number,
    topMeters: number,
    lengthMeters: number,
    material: Enum.Material
)
    local centre = Vector3.new(
        Units.metersToStuds(station.centreX),
        Units.metersToStuds((bottomMeters + topMeters) / 2),
        Units.metersToStuds(station.centreZ)
    )
    local look = Vector3.new(station.lookX, 0, station.lookZ)
    local size = Vector3.new(
        Units.metersToStuds(2 * halfWidthMeters),
        Units.metersToStuds(topMeters - bottomMeters),
        Units.metersToStuds(lengthMeters)
    )
    terrain:FillBlock(CFrame.lookAt(centre, centre + look), size, material)
    yieldPeriodically()
end

local function stationsAlong(layout: CanyonLayout.Layout, spacingMeters: number): { Station }
    local stations: { Station } = {}
    for _, point in CanyonLayout.sample(layout, spacingMeters) do
        table.insert(stations, {
            centreX = point.x,
            centreZ = point.z,
            floorMeters = point.floorMeters,
            lookX = math.cos(point.headingRadians),
            lookZ = math.sin(point.headingRadians),
        })
    end
    return stations
end

local function stationLengthMeters(spacingMeters: number, outerHalfWidthMeters: number): number
    local minimumRadius = CanyonLayout.minimumBendRadiusMeters(CanyonConfig.layout)
    local outerEdgeStretch = (minimumRadius + outerHalfWidthMeters) / minimumRadius
    return spacingMeters * outerEdgeStretch * STATION_OVERLAP_MARGIN
end

local function topTierHalfWidthMeters(): number
    return CanyonConfig.tiers[#CanyonConfig.tiers].halfWidthMeters
end

local function buildGround()
    local half = CanyonConfig.groundHalfExtentMeters
    local tilesPerSide = (2 * half) // GROUND_TILE_SIZE_METERS
    local tileSize = Vector3.new(
        Units.metersToStuds(GROUND_TILE_SIZE_METERS),
        Units.metersToStuds(GROUND_THICKNESS_METERS),
        Units.metersToStuds(GROUND_TILE_SIZE_METERS)
    )
    local firstTileCentre = -half + GROUND_TILE_SIZE_METERS / 2
    for column = 0, tilesPerSide - 1 do
        for row = 0, tilesPerSide - 1 do
            local centre = Vector3.new(
                Units.metersToStuds(firstTileCentre + column * GROUND_TILE_SIZE_METERS),
                Units.metersToStuds(-GROUND_THICKNESS_METERS / 2),
                Units.metersToStuds(firstTileCentre + row * GROUND_TILE_SIZE_METERS)
            )
            terrain:FillBlock(CFrame.new(centre), tileSize, GROUND_MATERIAL)
            yieldPeriodically()
        end
    end
end

local function raisePlateau(layout: CanyonLayout.Layout)
    local halfWidth = topTierHalfWidthMeters() + CanyonConfig.rimWidthMeters
    local length = stationLengthMeters(FILL_STATION_SPACING_METERS, halfWidth)
    for _, station in stationsAlong(layout, FILL_STATION_SPACING_METERS) do
        fillBox(station, halfWidth, 0, CanyonConfig.plateauTopMeters, length, WALL_MATERIAL)
    end
end

local function carveCanyon(stations: { Station })
    local length = stationLengthMeters(CARVE_STATION_SPACING_METERS, topTierHalfWidthMeters())
    local carveTop = CanyonConfig.plateauTopMeters + CARVE_OVERSHOOT_ABOVE_PLATEAU_METERS
    for _, station in stations do
        local depth = CanyonConfig.plateauTopMeters - station.floorMeters
        for _, tier in CanyonConfig.tiers do
            local tierBottom = station.floorMeters + tier.startHeightFraction * depth
            fillBox(station, tier.halfWidthMeters, tierBottom, carveTop, length, Enum.Material.Air)
        end
    end
end

local function surfaceFloor(stations: { Station })
    local halfWidth = CanyonConfig.tiers[1].halfWidthMeters
    local length = stationLengthMeters(CARVE_STATION_SPACING_METERS, halfWidth)
    for _, station in stations do
        local top = station.floorMeters
        fillBox(station, halfWidth, top - FLOOR_LAYER_THICKNESS_METERS, top, length, FLOOR_MATERIAL)
    end
end

local function airStart(layout: CanyonLayout.Layout): (Vector3, Vector3)
    local point = CanyonLayout.pointAt(layout, CanyonConfig.airStartDistanceMeters)
    local position = Vector3.new(
        Units.metersToStuds(point.x),
        Units.metersToStuds(point.floorMeters + CanyonConfig.airStartHeightAboveFloorMeters),
        Units.metersToStuds(point.z)
    )
    return position, Vector3.new(math.cos(point.headingRadians), 0, math.sin(point.headingRadians))
end

function CanyonTerrain.build()
    local layout = CanyonLayout.generate(CanyonConfig.layout)
    local carveStations = stationsAlong(layout, CARVE_STATION_SPACING_METERS)
    buildGround()
    raisePlateau(layout)
    carveCanyon(carveStations)
    surfaceFloor(carveStations)
    local airStartPosition, airStartLook = airStart(layout)
    local folder = Instance.new("Folder")
    folder.Name = MapContract.FOLDER_NAME
    folder:SetAttribute(MapContract.AIR_START_POSITION_ATTRIBUTE, airStartPosition)
    folder:SetAttribute(MapContract.AIR_START_LOOK_ATTRIBUTE, airStartLook)
    folder.Parent = workspace
end

return CanyonTerrain
