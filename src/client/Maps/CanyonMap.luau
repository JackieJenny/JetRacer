--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CanyonConfig = require(Shared.Course.CanyonConfig)
local CanyonGeometry = require(Shared.Course.CanyonGeometry)
local CanyonLayout = require(Shared.Course.CanyonLayout)
local MapContract = require(Shared.MapContract)
local Units = require(Shared.Units)

type SurfaceStyle = { material: Enum.Material, color: Color3 }

local SURFACE_STYLES: { [CanyonGeometry.Surface]: SurfaceStyle } = {
    Ground = { material = Enum.Material.Grass, color = Color3.fromRGB(106, 127, 63) },
    Wall = { material = Enum.Material.Sandstone, color = Color3.fromRGB(137, 90, 71) },
    Floor = { material = Enum.Material.Sand, color = Color3.fromRGB(143, 126, 95) },
}

local CanyonMap = {}

local function newTemplate(surface: CanyonGeometry.Surface): Part
    local style = SURFACE_STYLES[surface]
    local part = Instance.new("Part")
    part.Name = surface
    part.Anchored = true
    part.CanTouch = false
    part.Material = style.material
    part.Color = style.color
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    return part
end

local function boxCFrame(box: CanyonGeometry.Box): CFrame
    local cosHeading, sinHeading = math.cos(box.headingRadians), math.sin(box.headingRadians)
    local cosPitch, sinPitch = math.cos(box.pitchRadians), math.sin(box.pitchRadians)
    local position = Vector3.new(
        Units.metersToStuds(box.centreX),
        Units.metersToStuds(box.centreY),
        Units.metersToStuds(box.centreZ)
    )
    local right = Vector3.new(-sinHeading, 0, cosHeading)
    local up = Vector3.new(-cosHeading * sinPitch, cosPitch, -sinHeading * sinPitch)
    return CFrame.fromMatrix(position, right, up)
end

local function boxSize(box: CanyonGeometry.Box): Vector3
    return Vector3.new(
        Units.metersToStuds(box.widthMeters),
        Units.metersToStuds(box.heightMeters),
        Units.metersToStuds(box.lengthMeters)
    )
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

function CanyonMap.build()
    local layout = CanyonLayout.generate(CanyonConfig.layout)
    local folder = Instance.new("Folder")
    folder.Name = MapContract.FOLDER_NAME
    local templates = {
        Ground = newTemplate("Ground"),
        Wall = newTemplate("Wall"),
        Floor = newTemplate("Floor"),
    }
    for _, box in CanyonGeometry.boxes(layout, CanyonConfig.geometry) do
        local part = templates[box.surface]:Clone()
        part.Size = boxSize(box)
        part.CFrame = boxCFrame(box)
        part.Parent = folder
    end
    local airStartPosition, airStartLook = airStart(layout)
    folder:SetAttribute(MapContract.AIR_START_POSITION_ATTRIBUTE, airStartPosition)
    folder:SetAttribute(MapContract.AIR_START_LOOK_ATTRIBUTE, airStartLook)
    folder.Parent = workspace
end

return CanyonMap
