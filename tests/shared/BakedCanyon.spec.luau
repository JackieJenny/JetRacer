--!strict
local CanyonConfig = require("../../src/shared/Course/CanyonConfig")
local CanyonGeometry = require("../../src/shared/Course/CanyonGeometry")
local CanyonLayout = require("../../src/shared/Course/CanyonLayout")
local MapContract = require("../../src/shared/MapContract")
local TestKit = require("../TestKit")
local Units = require("../../src/shared/Units")
local Vec3 = require("../../src/shared/Math/Vec3")

local untypedRequire = require :: any
local fs: { readFile: (string) -> any } = untypedRequire("@lune/fs")
local roblox: any = untypedRequire("@lune/roblox")

local BAKED_PATH = "assets/maps/Canyon.rbxm"
local STALE_MESSAGE = "baked canyon is out of date: run lune run scripts/bake-map"
local SIZE_TOLERANCE_STUDS = 0.01
local POSITION_TOLERANCE_STUDS = 0.01
local INTERIOR_FRACTION = 0.4

local function studs(meters: number): number
    return Units.metersToStuds(meters)
end

local function nearlyEqual(actual: number, expected: number, tolerance: number): boolean
    return math.abs(actual - expected) <= tolerance
end

local function expectedPartSize(box: CanyonGeometry.Box): (number, number, number)
    local width, height, length = studs(box.widthMeters), studs(box.heightMeters), studs(box.lengthMeters)
    if box.shape == "Wedge" then
        return length, height, width
    end
    return width, height, length
end

local function pointInside(
    part: any,
    box: CanyonGeometry.Box,
    axes: CanyonGeometry.BoxAxes,
    up: number
): boolean
    local halfWidth, halfHeight, halfLength =
        studs(box.widthMeters) / 2, studs(box.heightMeters) / 2, studs(box.lengthMeters) / 2
    local offset = Vec3.add(
        Vec3.add(
            Vec3.scale(axes.right, INTERIOR_FRACTION * halfWidth),
            Vec3.scale(axes.up, up * INTERIOR_FRACTION * halfHeight)
        ),
        Vec3.scale(axes.look, INTERIOR_FRACTION * halfLength)
    )
    local world = roblox.Vector3.new(
        studs(box.centreX) + offset.x,
        studs(box.centreY) + offset.y,
        studs(box.centreZ) + offset.z
    )
    local local3 = part.CFrame:PointToObjectSpace(world)
    local half = part.Size / 2
    local nx, ny, nz = local3.X / half.X, local3.Y / half.Y, local3.Z / half.Z
    if math.abs(nx) > 1 or math.abs(ny) > 1 or math.abs(nz) > 1 then
        return false
    end
    if box.shape == "Wedge" then
        return ny <= nz + 1e-6
    end
    return true
end

TestKit.test("the baked canyon matches the generator", function()
    local layout = CanyonLayout.generate(CanyonConfig.layout)
    local boxes = CanyonGeometry.boxes(layout, CanyonConfig.geometry)

    local ok, model = pcall(function()
        return roblox.deserializeModel(fs.readFile(BAKED_PATH))
    end)
    TestKit.expectTrue(ok and #model == 1, STALE_MESSAGE .. " (the baked file is missing or unreadable)")
    if not ok or #model ~= 1 then
        return
    end

    local folder = model[1]
    local parts = folder:GetChildren()
    TestKit.expectTrue(
        folder.Name == MapContract.FOLDER_NAME,
        "the baked folder is named " .. MapContract.FOLDER_NAME
    )
    TestKit.expectTrue(
        #parts == #boxes,
        STALE_MESSAGE .. string.format(" (%d parts, expected %d)", #parts, #boxes)
    )
    if #parts ~= #boxes then
        return
    end

    local mismatches = 0
    local firstMismatch = ""
    for index, box in boxes do
        local part = parts[index]
        local axes = CanyonGeometry.axes(box)
        local width, height, length = expectedPartSize(box)
        local matches = part.Name == box.surface
            and part.ClassName == (if box.shape == "Wedge" then "WedgePart" else "Part")
            and nearlyEqual(part.Size.X, width, SIZE_TOLERANCE_STUDS)
            and nearlyEqual(part.Size.Y, height, SIZE_TOLERANCE_STUDS)
            and nearlyEqual(part.Size.Z, length, SIZE_TOLERANCE_STUDS)
            and nearlyEqual(part.CFrame.Position.X, studs(box.centreX), POSITION_TOLERANCE_STUDS)
            and nearlyEqual(part.CFrame.Position.Y, studs(box.centreY), POSITION_TOLERANCE_STUDS)
            and nearlyEqual(part.CFrame.Position.Z, studs(box.centreZ), POSITION_TOLERANCE_STUDS)
            and pointInside(part, box, axes, if box.shape == "Wedge" then -1 else 1)
        if not matches then
            mismatches += 1
            if firstMismatch == "" then
                firstMismatch = string.format("part %d (%s)", index, box.surface)
            end
        end
    end
    TestKit.expectTrue(
        mismatches == 0,
        STALE_MESSAGE .. string.format(" (%d mismatches, first at %s)", mismatches, firstMismatch)
    )

    local start = CanyonGeometry.airStart(
        layout,
        CanyonConfig.airStartDistanceMeters,
        CanyonConfig.airStartHeightAboveFloorMeters
    )
    local position = folder:GetAttribute(MapContract.AIR_START_POSITION_ATTRIBUTE)
    local look = folder:GetAttribute(MapContract.AIR_START_LOOK_ATTRIBUTE)
    TestKit.expectTrue(
        typeof(position) == "Vector3" and typeof(look) == "Vector3",
        STALE_MESSAGE .. " (air start attributes)"
    )
    if typeof(position) == "Vector3" and typeof(look) == "Vector3" then
        TestKit.expectNear(position.X, studs(start.x), POSITION_TOLERANCE_STUDS)
        TestKit.expectNear(position.Y, studs(start.y), POSITION_TOLERANCE_STUDS)
        TestKit.expectNear(position.Z, studs(start.z), POSITION_TOLERANCE_STUDS)
        TestKit.expectNear(look.X, math.cos(start.headingRadians), 1e-6)
        TestKit.expectNear(look.Z, math.sin(start.headingRadians), 1e-6)
    end
end)
