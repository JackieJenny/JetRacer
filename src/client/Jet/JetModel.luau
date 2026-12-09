--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CollisionGroups = require(Shared.CollisionGroups)
local Types = require(Shared.Types)
local Vec3 = require(Shared.Math.Vec3)
local WorldSpace = require(script.Parent.WorldSpace)

type PartSpec = { name: string, sizeMeters: Vec3.Vec3, offsetMeters: Vec3.Vec3, color: Color3 }

local BODY_COLOR = Color3.fromRGB(120, 130, 140)
local COCKPIT_FRAME_COLOR = Color3.fromRGB(45, 48, 52)
local PILOT_EYE_OFFSET_METERS = Vec3.new(0, 1.1, -3.5)
local VISIBLE_TRANSPARENCY = 0
local HIDDEN_TRANSPARENCY = 1

local JET_PART_SPECS: { PartSpec } = {
    { name = "Fuselage", sizeMeters = Vec3.new(1.4, 1.6, 15), offsetMeters = Vec3.zero, color = BODY_COLOR },
    {
        name = "Wing",
        sizeMeters = Vec3.new(9.144, 0.25, 4),
        offsetMeters = Vec3.new(0, -0.2, 1),
        color = BODY_COLOR,
    },
    {
        name = "HorizontalTail",
        sizeMeters = Vec3.new(5.6, 0.2, 2),
        offsetMeters = Vec3.new(0, 0, 6.5),
        color = BODY_COLOR,
    },
    {
        name = "VerticalTail",
        sizeMeters = Vec3.new(0.25, 3, 2.6),
        offsetMeters = Vec3.new(0, 2.2, 6.2),
        color = BODY_COLOR,
    },
    {
        name = "CanopyRailLeft",
        sizeMeters = Vec3.new(0.08, 0.08, 2.6),
        offsetMeters = Vec3.new(-0.55, 1.0, -3.3),
        color = COCKPIT_FRAME_COLOR,
    },
    {
        name = "CanopyRailRight",
        sizeMeters = Vec3.new(0.08, 0.08, 2.6),
        offsetMeters = Vec3.new(0.55, 1.0, -3.3),
        color = COCKPIT_FRAME_COLOR,
    },
    {
        name = "CanopyBowPostLeft",
        sizeMeters = Vec3.new(0.08, 0.55, 0.08),
        offsetMeters = Vec3.new(-0.55, 1.28, -4.6),
        color = COCKPIT_FRAME_COLOR,
    },
    {
        name = "CanopyBowPostRight",
        sizeMeters = Vec3.new(0.08, 0.55, 0.08),
        offsetMeters = Vec3.new(0.55, 1.28, -4.6),
        color = COCKPIT_FRAME_COLOR,
    },
    {
        name = "CanopyBowTop",
        sizeMeters = Vec3.new(1.18, 0.08, 0.08),
        offsetMeters = Vec3.new(0, 1.55, -4.6),
        color = COCKPIT_FRAME_COLOR,
    },
    {
        name = "Glareshield",
        sizeMeters = Vec3.new(1.0, 0.25, 0.6),
        offsetMeters = Vec3.new(0, 0.85, -4.6),
        color = COCKPIT_FRAME_COLOR,
    },
}

local JetModel = {
    PILOT_EYE_OFFSET_METERS = PILOT_EYE_OFFSET_METERS,
}
JetModel.__index = JetModel

export type JetModel = typeof(setmetatable({} :: { model: Model, parts: { BasePart } }, JetModel))

local function newJetPart(spec: PartSpec, parent: Model): Part
    local part = Instance.new("Part")
    part.Name = spec.name
    part.Size = WorldSpace.toStuds(spec.sizeMeters)
    part.CFrame = CFrame.new(WorldSpace.toStuds(spec.offsetMeters))
    part.Anchored = true
    part.CanCollide = false
    part.CanQuery = false
    part.CanTouch = false
    part.CollisionGroup = CollisionGroups.JETS
    part.Color = spec.color
    part.Material = Enum.Material.SmoothPlastic
    part.Parent = parent
    return part
end

function JetModel.new(): JetModel
    local model = Instance.new("Model")
    model.Name = "Jet"
    local parts: { BasePart } = {}
    for _, spec in JET_PART_SPECS do
        table.insert(parts, newJetPart(spec, model))
    end
    model.PrimaryPart = parts[1]
    model.Parent = workspace
    return setmetatable({ model = model, parts = parts }, JetModel)
end

function JetModel.setPose(self: JetModel, state: Types.FlightState)
    self.model:PivotTo(WorldSpace.poseCFrame(state.position, state.orientation))
end

function JetModel.setInterpolatedPose(
    self: JetModel,
    previous: Types.FlightState,
    current: Types.FlightState,
    alpha: number
)
    local previousCFrame = WorldSpace.poseCFrame(previous.position, previous.orientation)
    local currentCFrame = WorldSpace.poseCFrame(current.position, current.orientation)
    self.model:PivotTo(previousCFrame:Lerp(currentCFrame, alpha))
end

function JetModel.setCrashed(self: JetModel, crashed: boolean)
    local transparency = if crashed then HIDDEN_TRANSPARENCY else VISIBLE_TRANSPARENCY
    for _, part in self.parts do
        part.Transparency = transparency
    end
end

return JetModel
