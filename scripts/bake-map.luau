--!strict
local CanyonConfig = require("../src/shared/Course/CanyonConfig")
local CanyonGeometry = require("../src/shared/Course/CanyonGeometry")
local CanyonLayout = require("../src/shared/Course/CanyonLayout")
local MapContract = require("../src/shared/MapContract")
local Units = require("../src/shared/Units")
local WaterRipples = require("../src/shared/WaterRipples")

local untypedRequire = require :: any
local fs: { writeDir: (string) -> (), writeFile: (string, any) -> (), isDir: (string) -> boolean } =
    untypedRequire("@lune/fs")
local roblox: any = untypedRequire("@lune/roblox")

local OUTPUT_DIRECTORY = "assets/maps"
local OUTPUT_PATH = OUTPUT_DIRECTORY .. "/Canyon.rbxm"

local MATERIALS: { [CanyonGeometry.Surface]: any } = {
    Ground = roblox.Enum.Material.Grass,
    Floor = roblox.Enum.Material.Glass,
    Core = roblox.Enum.Material.Sandstone,
    Rock = roblox.Enum.Material.Sandstone,
}

local REFLECTANCE: { [CanyonGeometry.Surface]: number } = {
    Ground = 0,
    Floor = 0.3,
    Core = 0,
    Rock = 0,
}

local function studs(meters: number): number
    return Units.metersToStuds(meters)
end

local function vector(value: { x: number, y: number, z: number }): any
    return roblox.Vector3.new(value.x, value.y, value.z)
end

local function wedgeFrameWithTallBackOnBoxRight(axes: CanyonGeometry.BoxAxes, position: any): any
    return roblox.CFrame.fromMatrix(position, vector(axes.look), vector(axes.up), vector(axes.right))
end

local function blockFrame(axes: CanyonGeometry.BoxAxes, position: any): any
    return roblox.CFrame.fromMatrix(position, vector(axes.right), vector(axes.up), vector(axes.look) * -1)
end

local function frameOf(box: CanyonGeometry.Box, position: any): any
    local axes = CanyonGeometry.axes(box)
    if box.shape == "Wedge" then
        return wedgeFrameWithTallBackOnBoxRight(axes, position)
    end
    return blockFrame(axes, position)
end

local function sizeOf(box: CanyonGeometry.Box): any
    local width, height, length = studs(box.widthMeters), studs(box.heightMeters), studs(box.lengthMeters)
    if box.shape == "Wedge" then
        return roblox.Vector3.new(length, height, width)
    end
    return roblox.Vector3.new(width, height, length)
end

local TEXTURE_U_ALIGNMENT_SIGN = 1
local TEXTURE_V_ALIGNMENT_SIGN = 1

local function newWaterRipples(part: any): any
    local cframe = part.CFrame
    local halfSize = part.Size / 2
    local faceOrigin = cframe:PointToWorldSpace(roblox.Vector3.new(-halfSize.X, halfSize.Y, -halfSize.Z))
    local uAxis = cframe.RightVector * TEXTURE_U_ALIGNMENT_SIGN
    local vAxis = cframe.LookVector * -TEXTURE_V_ALIGNMENT_SIGN
    local texture = roblox.Instance.new("Texture")
    texture.Name = WaterRipples.TEXTURE_NAME
    texture.Face = roblox.Enum.NormalId.Top
    texture.Texture = WaterRipples.TEXTURE
    texture.StudsPerTileU = WaterRipples.STUDS_PER_TILE
    texture.StudsPerTileV = WaterRipples.STUDS_PER_TILE
    texture.OffsetStudsU = WaterRipples.continuousOffsetStuds(faceOrigin:Dot(uAxis))
    texture.OffsetStudsV = WaterRipples.continuousOffsetStuds(faceOrigin:Dot(vAxis))
    texture.Color3 = roblox.Color3.new(0, 0, 0)
    texture.Transparency = WaterRipples.OVERLAY_TRANSPARENCY
    return texture
end

local function newPart(box: CanyonGeometry.Box): any
    local part = roblox.Instance.new(if box.shape == "Wedge" then "WedgePart" else "Part")
    part.Name = box.surface
    part.Anchored = true
    part.CanTouch = false
    part.Material = MATERIALS[box.surface]
    part.Reflectance = REFLECTANCE[box.surface]
    part.Color = roblox.Color3.fromRGB(box.color.red, box.color.green, box.color.blue)
    part.TopSurface = roblox.Enum.SurfaceType.Smooth
    part.BottomSurface = roblox.Enum.SurfaceType.Smooth
    part.Size = sizeOf(box)
    part.CFrame = frameOf(box, roblox.Vector3.new(studs(box.centreX), studs(box.centreY), studs(box.centreZ)))
    if box.surface == "Floor" then
        newWaterRipples(part).Parent = part
    end
    return part
end

local layout = CanyonLayout.generate(CanyonConfig.layout)
local boxes = CanyonGeometry.boxes(layout, CanyonConfig.geometry)

local folder = roblox.Instance.new("Folder")
folder.Name = MapContract.FOLDER_NAME
for _, box in boxes do
    newPart(box).Parent = folder
end

local start = CanyonGeometry.airStart(
    layout,
    CanyonConfig.airStartDistanceMeters,
    CanyonConfig.airStartHeightAboveFloorMeters
)
folder:SetAttribute(
    MapContract.AIR_START_POSITION_ATTRIBUTE,
    roblox.Vector3.new(studs(start.x), studs(start.y), studs(start.z))
)
folder:SetAttribute(
    MapContract.AIR_START_LOOK_ATTRIBUTE,
    roblox.Vector3.new(math.cos(start.headingRadians), 0, math.sin(start.headingRadians))
)

if not fs.isDir(OUTPUT_DIRECTORY) then
    fs.writeDir(OUTPUT_DIRECTORY)
end
fs.writeFile(OUTPUT_PATH, roblox.serializeModel({ folder }))
print(string.format("Baked %d parts to %s", #boxes, OUTPUT_PATH))
