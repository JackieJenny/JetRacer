--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Client = script.Parent.Parent
local Engine = require(Shared.FlightModel.Engine)
local HudFormat = require(Shared.HudFormat)
local Types = require(Shared.Types)
local Units = require(Shared.Units)

local ProximitySensor = require(Client.Jet.ProximitySensor)

local RADAR_ALTIMETER_RANGE_STUDS = Units.metersToStuds(5000)
local HUD_DISPLAY_ORDER = 10

local HUD_COLOR = Color3.fromRGB(120, 255, 140)
local WARNING_COLOR = Color3.fromRGB(255, 190, 60)
local AFTERBURNER_COLOR = Color3.fromRGB(255, 120, 40)
local CAUTION_COLOR = Color3.fromRGB(255, 150, 40)
local CRITICAL_COLOR = Color3.fromRGB(255, 60, 60)
local HEALTH_BAND_COLORS: { [HudFormat.HealthBand]: Color3 } = {
    green = HUD_COLOR,
    orange = CAUTION_COLOR,
    red = CRITICAL_COLOR,
}
local HUD_FONT = Enum.Font.Code
local READOUT_TEXT_SIZE = 20
local INDICATOR_TEXT_SIZE = 18
local PROXIMITY_WARNING_TEXT_SIZE = 32

local READOUT_PANEL_LEFT_PX = 24
local READOUT_PANEL_TOP_FROM_CENTER_PX = -80
local READOUT_PANEL_POSITION = UDim2.new(0, READOUT_PANEL_LEFT_PX, 0.5, READOUT_PANEL_TOP_FROM_CENTER_PX)
local READOUT_LINE_COUNT = 5
local READOUT_LINE_HEIGHT_PX = 26
local READOUT_WIDTH_PX = 200

local AIRFRAME_PANEL_GAP_PX = 12
local AIRFRAME_PANEL_TOP_FROM_CENTER_PX = READOUT_PANEL_TOP_FROM_CENTER_PX
    + READOUT_LINE_COUNT * READOUT_LINE_HEIGHT_PX
    + AIRFRAME_PANEL_GAP_PX
local AIRFRAME_PANEL_POSITION = UDim2.new(0, READOUT_PANEL_LEFT_PX, 0.5, AIRFRAME_PANEL_TOP_FROM_CENTER_PX)
local HEALTH_BAR_HEIGHT_PX = 10
local STATUS_TAG_GAP_PX = 6
local STATUS_TAG_TOP_PX = READOUT_LINE_HEIGHT_PX + HEALTH_BAR_HEIGHT_PX + STATUS_TAG_GAP_PX
local AIRFRAME_PANEL_HEIGHT_PX = STATUS_TAG_TOP_PX + READOUT_LINE_HEIGHT_PX
local INTACT_DAMAGE = 0

local PROXIMITY_WARNING_POSITION = UDim2.fromScale(0.5, 0.3)
local PROXIMITY_WARNING_SIZE = UDim2.fromOffset(320, 40)
local FLASH_CYCLE_START_PHASE = 0

local THROTTLE_BAR_POSITION = UDim2.new(1, -60, 0.5, -100)
local THROTTLE_BAR_SIZE = UDim2.fromOffset(18, 200)
local AFTERBURNER_LABEL_SIZE = UDim2.fromOffset(40, INDICATOR_TEXT_SIZE)
local AFTERBURNER_LABEL_GAP_PX = 6
local AIRBRAKE_LABEL_TOP_PX = 60
local AIRBRAKE_LABEL_POSITION = UDim2.new(0.5, 0, 0, AIRBRAKE_LABEL_TOP_PX)
local INDICATOR_LABEL_SIZE = UDim2.fromOffset(120, INDICATOR_TEXT_SIZE)
local MANUAL_LABEL_SIZE = UDim2.fromOffset(260, INDICATOR_TEXT_SIZE)
local MANUAL_LABEL_GAP_PX = 6
local MANUAL_LABEL_POSITION =
    UDim2.new(0.5, 0, 0, AIRBRAKE_LABEL_TOP_PX + INDICATOR_TEXT_SIZE + MANUAL_LABEL_GAP_PX)
local BOOST_LABEL_POSITION =
    UDim2.new(0.5, 0, 0, AIRBRAKE_LABEL_TOP_PX + 2 * (INDICATOR_TEXT_SIZE + MANUAL_LABEL_GAP_PX))

local RETICLE_DIAMETER_PX = 30
local NOSE_MARKER_SIZE_PX = 14
local NOSE_MARKER_ROTATION_DEG = 45
local MARKER_STROKE_PX = 2

local Hud = {}
Hud.__index = Hud

export type ManualAxes = { pitch: boolean, roll: boolean, yaw: boolean }

export type HudControls = { throttle: number, airbrake: boolean, manualAxes: ManualAxes, boost: boolean }

type Readouts = {
    speed: TextLabel,
    mach: TextLabel,
    loadFactor: TextLabel,
    aoa: TextLabel,
    radarAltitude: TextLabel,
}

type AirframeDisplay = {
    healthLabel: TextLabel,
    healthFill: Frame,
    statusTag: TextLabel,
}

export type Hud = typeof(setmetatable(
    {} :: {
        screenGui: ScreenGui,
        readouts: Readouts,
        airframeDisplay: AirframeDisplay,
        proximityWarning: TextLabel,
        flashPhase: number,
        airframeLimits: Types.AirframeLimits,
        throttleFill: Frame,
        afterburnerLabel: TextLabel,
        airbrakeLabel: TextLabel,
        manualLabel: TextLabel,
        boostLabel: TextLabel,
        aimReticle: Frame,
        noseMarker: Frame,
        radarParams: RaycastParams,
    },
    Hud
))

local function newLabel(name: string, textSize: number, color: Color3, parent: Instance): TextLabel
    local label = Instance.new("TextLabel")
    label.Name = name
    label.BackgroundTransparency = 1
    label.Font = HUD_FONT
    label.TextSize = textSize
    label.TextColor3 = color
    label.TextStrokeTransparency = 0.5
    label.Text = ""
    label.Parent = parent
    return label
end

local function newReadout(name: string, lineIndex: number, parent: Instance): TextLabel
    local label = newLabel(name, READOUT_TEXT_SIZE, HUD_COLOR, parent)
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Size = UDim2.fromOffset(READOUT_WIDTH_PX, READOUT_LINE_HEIGHT_PX)
    label.Position = UDim2.fromOffset(0, lineIndex * READOUT_LINE_HEIGHT_PX)
    return label
end

local function newReadoutPanel(parent: Instance): Readouts
    local panel = Instance.new("Frame")
    panel.Name = "Readouts"
    panel.BackgroundTransparency = 1
    panel.Position = READOUT_PANEL_POSITION
    panel.Size = UDim2.fromOffset(READOUT_WIDTH_PX, READOUT_LINE_COUNT * READOUT_LINE_HEIGHT_PX)
    panel.Parent = parent
    return {
        speed = newReadout("Speed", 0, panel),
        mach = newReadout("Mach", 1, panel),
        loadFactor = newReadout("LoadFactor", 2, panel),
        aoa = newReadout("AngleOfAttack", 3, panel),
        radarAltitude = newReadout("RadarAltitude", 4, panel),
    }
end

local function addStroke(target: GuiObject, color: Color3)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color
    stroke.Thickness = MARKER_STROKE_PX
    stroke.Parent = target
end

local function newAirframeDisplay(parent: Instance): AirframeDisplay
    local panel = Instance.new("Frame")
    panel.Name = "Airframe"
    panel.BackgroundTransparency = 1
    panel.Position = AIRFRAME_PANEL_POSITION
    panel.Size = UDim2.fromOffset(READOUT_WIDTH_PX, AIRFRAME_PANEL_HEIGHT_PX)
    panel.Parent = parent

    local healthLabel = newReadout("Health", 0, panel)

    local track = Instance.new("Frame")
    track.Name = "HealthBar"
    track.BackgroundTransparency = 1
    track.Position = UDim2.fromOffset(0, READOUT_LINE_HEIGHT_PX)
    track.Size = UDim2.fromOffset(READOUT_WIDTH_PX, HEALTH_BAR_HEIGHT_PX)
    track.Parent = panel
    addStroke(track, HUD_COLOR)

    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.BorderSizePixel = 0
    fill.Parent = track

    local statusTag = newLabel("Status", READOUT_TEXT_SIZE, HUD_COLOR, panel)
    statusTag.TextXAlignment = Enum.TextXAlignment.Left
    statusTag.Position = UDim2.fromOffset(0, STATUS_TAG_TOP_PX)
    statusTag.Size = UDim2.fromOffset(READOUT_WIDTH_PX, READOUT_LINE_HEIGHT_PX)

    return { healthLabel = healthLabel, healthFill = fill, statusTag = statusTag }
end

local function newProximityWarning(parent: Instance): TextLabel
    local label = newLabel("ProximityWarning", PROXIMITY_WARNING_TEXT_SIZE, WARNING_COLOR, parent)
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.Position = PROXIMITY_WARNING_POSITION
    label.Size = PROXIMITY_WARNING_SIZE
    return label
end

local function newThrottleBar(parent: Instance): (Frame, TextLabel)
    local track = Instance.new("Frame")
    track.Name = "Throttle"
    track.BackgroundTransparency = 1
    track.Position = THROTTLE_BAR_POSITION
    track.Size = THROTTLE_BAR_SIZE
    track.Parent = parent
    addStroke(track, HUD_COLOR)

    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.AnchorPoint = Vector2.new(0, 1)
    fill.Position = UDim2.fromScale(0, 1)
    fill.BackgroundColor3 = HUD_COLOR
    fill.BorderSizePixel = 0
    fill.Parent = track

    local detent = Instance.new("Frame")
    detent.Name = "AfterburnerDetent"
    detent.AnchorPoint = Vector2.new(0, 0.5)
    detent.Position = UDim2.fromScale(0, 1 - Engine.AFTERBURNER_THRESHOLD)
    detent.Size = UDim2.new(1, 0, 0, MARKER_STROKE_PX)
    detent.BackgroundColor3 = AFTERBURNER_COLOR
    detent.BorderSizePixel = 0
    detent.Parent = track

    local afterburnerLabel = newLabel("Afterburner", INDICATOR_TEXT_SIZE, AFTERBURNER_COLOR, track)
    afterburnerLabel.Text = "AB"
    afterburnerLabel.AnchorPoint = Vector2.new(0.5, 1)
    afterburnerLabel.Position = UDim2.new(0.5, 0, 0, -AFTERBURNER_LABEL_GAP_PX)
    afterburnerLabel.Size = AFTERBURNER_LABEL_SIZE
    return fill, afterburnerLabel
end

local function newAirbrakeLabel(parent: Instance): TextLabel
    local label = newLabel("Airbrake", INDICATOR_TEXT_SIZE, WARNING_COLOR, parent)
    label.Text = "AIRBRAKE"
    label.AnchorPoint = Vector2.new(0.5, 0)
    label.Position = AIRBRAKE_LABEL_POSITION
    label.Size = INDICATOR_LABEL_SIZE
    return label
end

local function newManualLabel(parent: Instance): TextLabel
    local label = newLabel("Manual", INDICATOR_TEXT_SIZE, HUD_COLOR, parent)
    label.Text = "MANUAL"
    label.AnchorPoint = Vector2.new(0.5, 0)
    label.Position = MANUAL_LABEL_POSITION
    label.Size = MANUAL_LABEL_SIZE
    label.Visible = false
    return label
end

local function manualLabelText(manualAxes: ManualAxes): string?
    local heldAxisNames = {}
    if manualAxes.pitch then
        table.insert(heldAxisNames, "PITCH")
    end
    if manualAxes.roll then
        table.insert(heldAxisNames, "ROLL")
    end
    if manualAxes.yaw then
        table.insert(heldAxisNames, "YAW")
    end
    if #heldAxisNames == 0 then
        return nil
    end
    return "MANUAL " .. table.concat(heldAxisNames, " ")
end

local function showManualAxes(label: TextLabel, manualAxes: ManualAxes)
    local text = manualLabelText(manualAxes)
    label.Visible = text ~= nil
    if text then
        label.Text = text
    end
end

local function newBoostLabel(parent: Instance): TextLabel
    local label = newLabel("Boost", INDICATOR_TEXT_SIZE, AFTERBURNER_COLOR, parent)
    label.Text = "BOOST"
    label.AnchorPoint = Vector2.new(0.5, 0)
    label.Position = BOOST_LABEL_POSITION
    label.Size = INDICATOR_LABEL_SIZE
    label.Visible = false
    return label
end

local function newMarker(name: string, sizePx: number, rotationDeg: number, parent: Instance): Frame
    local marker = Instance.new("Frame")
    marker.Name = name
    marker.AnchorPoint = Vector2.new(0.5, 0.5)
    marker.Size = UDim2.fromOffset(sizePx, sizePx)
    marker.Rotation = rotationDeg
    marker.BackgroundTransparency = 1
    marker.Parent = parent
    addStroke(marker, HUD_COLOR)
    return marker
end

local function newAimReticle(parent: Instance): Frame
    local reticle = newMarker("AimReticle", RETICLE_DIAMETER_PX, 0, parent)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.5, 0)
    corner.Parent = reticle
    return reticle
end

local function newRadarParams(ignore: { Instance }): RaycastParams
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignore
    return params
end

function Hud.new(playerGui: PlayerGui, radarIgnore: { Instance }, airframeLimits: Types.AirframeLimits): Hud
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "Hud"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = true
    screenGui.DisplayOrder = HUD_DISPLAY_ORDER
    local readouts = newReadoutPanel(screenGui)
    local throttleFill, afterburnerLabel = newThrottleBar(screenGui)
    local self = setmetatable({
        screenGui = screenGui,
        readouts = readouts,
        airframeDisplay = newAirframeDisplay(screenGui),
        proximityWarning = newProximityWarning(screenGui),
        flashPhase = FLASH_CYCLE_START_PHASE,
        airframeLimits = airframeLimits,
        throttleFill = throttleFill,
        afterburnerLabel = afterburnerLabel,
        airbrakeLabel = newAirbrakeLabel(screenGui),
        manualLabel = newManualLabel(screenGui),
        boostLabel = newBoostLabel(screenGui),
        aimReticle = newAimReticle(screenGui),
        noseMarker = newMarker("NoseMarker", NOSE_MARKER_SIZE_PX, NOSE_MARKER_ROTATION_DEG, screenGui),
        radarParams = newRadarParams(radarIgnore),
    }, Hud)
    screenGui.Parent = playerGui
    return self
end

local function radarAltitudeMeters(jetPositionStuds: Vector3, params: RaycastParams): number?
    local hit = workspace:Raycast(jetPositionStuds, Vector3.new(0, -RADAR_ALTIMETER_RANGE_STUDS, 0), params)
    if hit == nil then
        return nil
    end
    return Units.studsToMeters(hit.Distance)
end

local function showHealth(display: AirframeDisplay, damage: number)
    local bandColor = HEALTH_BAND_COLORS[HudFormat.healthBand(damage)]
    display.healthLabel.Text = HudFormat.formatHealth(damage)
    display.healthLabel.TextColor3 = bandColor
    display.healthFill.Size = UDim2.fromScale(1 - damage, 1)
    display.healthFill.BackgroundColor3 = bandColor
end

local function showStatus(statusTag: TextLabel, status: HudFormat.AirframeStatus?)
    statusTag.Visible = status ~= nil
    statusTag.Text = status or ""
end

local function hideProximityWarning(self: Hud)
    self.flashPhase = FLASH_CYCLE_START_PHASE
    self.proximityWarning.Visible = false
end

local function showProximityWarning(self: Hud, warning: HudFormat.ProximityWarning?, frameSeconds: number)
    if warning == nil then
        hideProximityWarning(self)
        return
    end
    local label = self.proximityWarning
    label.Text = warning.text
    if warning.critical then
        label.TextColor3 = CRITICAL_COLOR
        label.Visible = true
        return
    end
    local flashPhase, flashVisible =
        HudFormat.advanceFlashPhase(self.flashPhase, warning.flashHz, frameSeconds)
    self.flashPhase = flashPhase
    label.TextColor3 = WARNING_COLOR
    label.Visible = flashVisible
end

function Hud.resetAirframeDisplay(self: Hud)
    showHealth(self.airframeDisplay, INTACT_DAMAGE)
    showStatus(self.airframeDisplay.statusTag, nil)
    hideProximityWarning(self)
end

local function placeMarker(marker: GuiObject, viewportPoint: Vector2?)
    if viewportPoint == nil then
        marker.Visible = false
        return
    end
    marker.Visible = true
    marker.Position = UDim2.fromOffset(viewportPoint.X, viewportPoint.Y)
end

function Hud.update(
    self: Hud,
    telemetry: Types.Telemetry,
    controls: HudControls,
    engineSpool: number,
    airframe: Types.AirframeState,
    proximity: ProximitySensor.ProximityReading,
    frameSeconds: number,
    jetPositionStuds: Vector3,
    aimViewportPoint: Vector2?,
    noseViewportPoint: Vector2?
)
    self.readouts.speed.Text = HudFormat.formatSpeedKmh(telemetry.airspeed)
    self.readouts.mach.Text = HudFormat.formatMach(telemetry.mach)
    self.readouts.loadFactor.Text = HudFormat.formatG(telemetry.loadFactorG)
    self.readouts.aoa.Text = HudFormat.formatAoa(telemetry.aoaRad)
    self.readouts.radarAltitude.Text =
        HudFormat.formatRadarAltitude(radarAltitudeMeters(jetPositionStuds, self.radarParams))
    showHealth(self.airframeDisplay, airframe.damage)
    showStatus(
        self.airframeDisplay.statusTag,
        HudFormat.airframeStatus(
            telemetry.loadFactorG,
            telemetry.proximityFactor,
            airframe.damage,
            self.airframeLimits,
            controls.boost
        )
    )
    showProximityWarning(
        self,
        HudFormat.proximityWarning(proximity.distanceMeters, proximity.isStraightDown, self.airframeLimits),
        frameSeconds
    )
    self.throttleFill.Size = UDim2.fromScale(1, controls.throttle)
    self.afterburnerLabel.Visible = engineSpool > Engine.AFTERBURNER_THRESHOLD
    self.airbrakeLabel.Visible = controls.airbrake
    showManualAxes(self.manualLabel, controls.manualAxes)
    self.boostLabel.Visible = controls.boost
    placeMarker(self.aimReticle, aimViewportPoint)
    placeMarker(self.noseMarker, noseViewportPoint)
end

return Hud
