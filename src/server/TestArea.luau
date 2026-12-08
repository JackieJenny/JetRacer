--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapContract = require(Shared.MapContract)

local GROUND_SIZE_STUDS = 16000
local GROUND_TILE_SIZE_STUDS = 2000
local GROUND_THICKNESS_STUDS = 16
local GROUND_TOP_STUDS = 0
local GROUND_MATERIAL = Enum.Material.Grass

local PILLAR_COUNT = 10
local PILLAR_HEIGHT_STUDS = 300
local PILLAR_DIAMETER_STUDS = 60
local PILLAR_SPACING_STUDS = 1500
local PILLAR_LATERAL_OFFSET_STUDS = 600
local FIRST_PILLAR_Z_STUDS = 4500
local PILLAR_COLOR = Color3.fromRGB(230, 120, 40)

local CANYON_LENGTH_STUDS = 3000
local CANYON_WALL_GAP_STUDS = 400
local CANYON_WALL_HEIGHT_STUDS = 250
local CANYON_WALL_THICKNESS_STUDS = 50
local CANYON_WALL_SEGMENTS = 2
local CANYON_ENTRANCE_DISTANCE_AFTER_LAST_PILLAR_STUDS = 900
local CANYON_WALL_COLOR = Color3.fromRGB(150, 100, 70)

local AIR_START_POSITION_STUDS = Vector3.new(0, 400, 6000)
local AIR_START_LOOK_VECTOR = Vector3.new(0, 0, -1)

local TestArea = {}

local function buildGround()
    local tilesPerSide = GROUND_SIZE_STUDS // GROUND_TILE_SIZE_STUDS
    local firstTileCentre = -GROUND_SIZE_STUDS / 2 + GROUND_TILE_SIZE_STUDS / 2
    local tileSize = Vector3.new(GROUND_TILE_SIZE_STUDS, GROUND_THICKNESS_STUDS, GROUND_TILE_SIZE_STUDS)
    local tileCentreY = GROUND_TOP_STUDS - GROUND_THICKNESS_STUDS / 2
    for column = 0, tilesPerSide - 1 do
        for row = 0, tilesPerSide - 1 do
            local centre = Vector3.new(
                firstTileCentre + column * GROUND_TILE_SIZE_STUDS,
                tileCentreY,
                firstTileCentre + row * GROUND_TILE_SIZE_STUDS
            )
            workspace.Terrain:FillBlock(CFrame.new(centre), tileSize, GROUND_MATERIAL)
        end
    end
end

local function newAnchoredPart(
    name: string,
    size: Vector3,
    cframe: CFrame,
    color: Color3,
    parent: Instance
): Part
    local part = Instance.new("Part")
    part.Name = name
    part.Anchored = true
    part.Size = size
    part.CFrame = cframe
    part.Color = color
    part.Material = Enum.Material.Rock
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    part.Parent = parent
    return part
end

local function pillarCourseStepStuds(): number
    local lateralSwing = 2 * PILLAR_LATERAL_OFFSET_STUDS
    return math.sqrt(PILLAR_SPACING_STUDS * PILLAR_SPACING_STUDS - lateralSwing * lateralSwing)
end

local function lastPillarZStuds(): number
    return FIRST_PILLAR_Z_STUDS - (PILLAR_COUNT - 1) * pillarCourseStepStuds()
end

local function buildPillars(parent: Instance)
    local standUpright = CFrame.Angles(0, 0, math.pi / 2)
    local size = Vector3.new(PILLAR_HEIGHT_STUDS, PILLAR_DIAMETER_STUDS, PILLAR_DIAMETER_STUDS)
    for index = 1, PILLAR_COUNT do
        local side = if index % 2 == 1 then 1 else -1
        local position = Vector3.new(
            side * PILLAR_LATERAL_OFFSET_STUDS,
            GROUND_TOP_STUDS + PILLAR_HEIGHT_STUDS / 2,
            FIRST_PILLAR_Z_STUDS - (index - 1) * pillarCourseStepStuds()
        )
        local pillar = newAnchoredPart(
            string.format("Pillar%d", index),
            size,
            CFrame.new(position) * standUpright,
            PILLAR_COLOR,
            parent
        )
        pillar.Shape = Enum.PartType.Cylinder
    end
end

local function buildCanyon(parent: Instance)
    local entranceZ = lastPillarZStuds() - CANYON_ENTRANCE_DISTANCE_AFTER_LAST_PILLAR_STUDS
    local segmentLength = CANYON_LENGTH_STUDS / CANYON_WALL_SEGMENTS
    local segmentSize = Vector3.new(CANYON_WALL_THICKNESS_STUDS, CANYON_WALL_HEIGHT_STUDS, segmentLength)
    local wallCentreOffsetX = CANYON_WALL_GAP_STUDS / 2 + CANYON_WALL_THICKNESS_STUDS / 2
    local wallCentreY = GROUND_TOP_STUDS + CANYON_WALL_HEIGHT_STUDS / 2
    for _, side in { -1, 1 } do
        for segment = 1, CANYON_WALL_SEGMENTS do
            local centreZ = entranceZ - (segment - 0.5) * segmentLength
            local name = string.format("CanyonWall%s%d", if side < 0 then "Left" else "Right", segment)
            local cframe = CFrame.new(side * wallCentreOffsetX, wallCentreY, centreZ)
            newAnchoredPart(name, segmentSize, cframe, CANYON_WALL_COLOR, parent)
        end
    end
end

function TestArea.build()
    buildGround()
    local folder = Instance.new("Folder")
    folder.Name = MapContract.FOLDER_NAME
    folder:SetAttribute(MapContract.AIR_START_POSITION_ATTRIBUTE, AIR_START_POSITION_STUDS)
    folder:SetAttribute(MapContract.AIR_START_LOOK_ATTRIBUTE, AIR_START_LOOK_VECTOR)
    buildPillars(folder)
    buildCanyon(folder)
    folder.Parent = workspace
end

return TestArea
