--!strict
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CollisionGroups = require(Shared.CollisionGroups)
local F16 = require(Shared.Aircraft.F16)
local KeyboardStick = require(Shared.Control.KeyboardStick)
local MapContract = require(Shared.MapContract)
local MouseAimInstructor = require(Shared.Control.MouseAimInstructor)
local Quat = require(Shared.Math.Quat)
local Simulator = require(Shared.FlightModel.Simulator)
local Types = require(Shared.Types)
local Units = require(Shared.Units)
local Vec3 = require(Shared.Math.Vec3)

local LoadingCover = require(ReplicatedFirst:WaitForChild("First"):WaitForChild("LoadingCover"))

local Client = script.Parent.Parent
local ChaseCamera = require(Client.Camera.ChaseCamera)
local CockpitCamera = require(Client.Camera.CockpitCamera)
local SpeedEffects = require(Client.Camera.SpeedEffects)
local SpeedFieldOfView = require(Client.Camera.SpeedFieldOfView)
local Viewport = require(Client.Camera.Viewport)
local Collision = require(script.Parent.Collision)
local Hud = require(Client.UI.Hud)
local InputReader = require(Client.Input.InputReader)
local JetModel = require(script.Parent.JetModel)
local ProximitySensor = require(script.Parent.ProximitySensor)
local WorldSpace = require(script.Parent.WorldSpace)

local AIR_START_AIRSPEED_METERS_PER_SECOND = 250
local CRASH_DISPLAY_SECONDS = 2
local EXPLOSION_BLAST_RADIUS_STUDS = 20
local MARKER_PROJECTION_DISTANCE_STUDS = Units.metersToStuds(2000)
local PROXIMITY_SAMPLES_PER_SECOND = 30
local PROXIMITY_SAMPLE_INTERVAL_SECONDS = 1 / PROXIMITY_SAMPLES_PER_SECOND

local JOIN_WARM_UP_SECONDS = 3
local RESET_WARM_UP_SECONDS = 1
local COVER_FADE_IN_SECONDS = 0.25
local COVER_FADE_OUT_SECONDS = 0.5
local RESET_COVER_MESSAGE = ""

local WORLD_UP = Vec3.new(0, 1, 0)
local WORLD_WAIT_WARNING_SECONDS = 10

local INPUT_RENDER_STEP = "JetInput"
local FLIGHT_RENDER_STEP = "JetFlight"
local CAMERA_RENDER_STEP = "JetChaseCamera"
local HUD_RENDER_STEP = "JetHud"
local INPUT_RENDER_PRIORITY = Enum.RenderPriority.Input.Value
local FLIGHT_RENDER_PRIORITY = Enum.RenderPriority.Input.Value + 1
local CAMERA_RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 1
local HUD_RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 2

local function waitForCollisionGroup()
    local waitedSeconds = 0
    local nextWarningSeconds = WORLD_WAIT_WARNING_SECONDS
    while not PhysicsService:IsCollisionGroupRegistered(CollisionGroups.JETS) do
        waitedSeconds += task.wait()
        if waitedSeconds >= nextWarningSeconds then
            warn(
                string.format(
                    "JetController still waiting for collision group %q after %d s",
                    CollisionGroups.JETS,
                    nextWarningSeconds
                )
            )
            nextWarningSeconds += WORLD_WAIT_WARNING_SECONDS
        end
    end
end

local function waitForMap(): Instance
    local waitedSeconds = 0
    local map = workspace:WaitForChild(MapContract.FOLDER_NAME, WORLD_WAIT_WARNING_SECONDS)
    while map == nil do
        waitedSeconds += WORLD_WAIT_WARNING_SECONDS
        warn(
            string.format(
                "JetController still waiting for workspace.%s after %d s",
                MapContract.FOLDER_NAME,
                waitedSeconds
            )
        )
        map = workspace:WaitForChild(MapContract.FOLDER_NAME, WORLD_WAIT_WARNING_SECONDS)
    end
    return map
end

local function readAirStart(map: Instance): (Vec3.Vec3, Quat.Quat)
    local positionStuds = map:GetAttribute(MapContract.AIR_START_POSITION_ATTRIBUTE)
    local lookVector = map:GetAttribute(MapContract.AIR_START_LOOK_ATTRIBUTE)
    assert(typeof(positionStuds) == "Vector3", "map is missing its air start position")
    assert(typeof(lookVector) == "Vector3", "map is missing its air start look vector")
    local positionMeters = Vec3.new(
        Units.studsToMeters(positionStuds.X),
        Units.studsToMeters(positionStuds.Y),
        Units.studsToMeters(positionStuds.Z)
    )
    local yawRadians = math.atan2(-lookVector.X, -lookVector.Z)
    return positionMeters, Quat.fromAxisAngle(WORLD_UP, yawRadians)
end

waitForCollisionGroup()
local map = waitForMap()
local AIR_START_POSITION_METERS, AIR_START_HEADING = readAirStart(map)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
local jet = JetModel.new()
local input = InputReader.new()
local collisionIgnore: { Instance } = { jet.model }
local chaseCamera = ChaseCamera.new(workspace.CurrentCamera)
local cockpitCamera = CockpitCamera.new(workspace.CurrentCamera)
local speedEffects = SpeedEffects.new(workspace.CurrentCamera)
local speedFieldOfView = SpeedFieldOfView.new(workspace.CurrentCamera)
local hud = Hud.new(playerGui, collisionIgnore, F16.airframe)
local proximitySensor = ProximitySensor.new(collisionIgnore, F16.airframe.proximityRangeMeters)

local stepper = Simulator.newStepper()
local previousState: Types.FlightState
local currentState: Types.FlightState
local stepStartState: Types.FlightState
local crashSecondsRemaining: number? = nil
local latestTelemetry: Types.Telemetry? = nil
local alongTrackAccelerationMetersPerSecondSquared = 0
local latestProximity: ProximitySensor.ProximityReading
local secondsSinceProximitySample = 0
local function noManualAxes(): KeyboardStick.HeldAxes
    return { pitch = false, roll = false, yaw = false }
end

local keyboardMix = KeyboardStick.initial()
local manualAxes = noManualAxes()
local instructorMemory = MouseAimInstructor.initialMemory()

type CameraView = "chase" | "cockpit"
local cameraView: CameraView = "chase"

type CoverState = "holding" | "revealing" | "open"
local coverState: CoverState = "holding"

local function sampleProximity()
    latestProximity = proximitySensor:sample(currentState.position, currentState.orientation)
end

local function sampleProximityWhenDue(frameSeconds: number)
    secondsSinceProximitySample += frameSeconds
    if secondsSinceProximitySample >= PROXIMITY_SAMPLE_INTERVAL_SECONDS then
        secondsSinceProximitySample %= PROXIMITY_SAMPLE_INTERVAL_SECONDS
        sampleProximity()
    end
end

local function respawn()
    stepper = Simulator.newStepper()
    currentState = Simulator.initialState(
        AIR_START_POSITION_METERS,
        AIR_START_HEADING,
        AIR_START_AIRSPEED_METERS_PER_SECOND
    )
    previousState = currentState
    crashSecondsRemaining = nil
    latestTelemetry = nil
    alongTrackAccelerationMetersPerSecondSquared = 0
    hud:resetAirframeDisplay()
    input:reset(Quat.forward(AIR_START_HEADING))
    chaseCamera:reset()
    cockpitCamera:reset()
    speedFieldOfView:reset()
    speedEffects:reset()
    jet:setCrashed(false)
    jet:setPose(currentState)
    secondsSinceProximitySample = 0
    keyboardMix = KeyboardStick.initial()
    manualAxes = noManualAxes()
    instructorMemory = MouseAimInstructor.initialMemory()
    sampleProximity()
end

local function jetPositionAtContact(fromMeters: Vec3.Vec3, toMeters: Vec3.Vec3, hit: RaycastResult): Vec3.Vec3
    local travelDirection = Vec3.normalize(Vec3.sub(toMeters, fromMeters), Vec3.zero)
    return Vec3.add(fromMeters, Vec3.scale(travelDirection, Units.studsToMeters(hit.Distance)))
end

local function spawnExplosion(positionMeters: Vec3.Vec3)
    local explosion = Instance.new("Explosion")
    explosion.Position = WorldSpace.toStuds(positionMeters)
    explosion.BlastPressure = 0
    explosion.BlastRadius = EXPLOSION_BLAST_RADIUS_STUDS
    explosion.DestroyJointRadiusPercent = 0
    explosion.ExplosionType = Enum.ExplosionType.NoCraters
    explosion.Parent = workspace
end

local function crash(stateBeforeHit: Types.FlightState, contactPositionMeters: Vec3.Vec3)
    local frozenState = table.clone(stateBeforeHit)
    frozenState.position = contactPositionMeters
    previousState = frozenState
    currentState = frozenState
    crashSecondsRemaining = CRASH_DISPLAY_SECONDS
    alongTrackAccelerationMetersPerSecondSquared = 0
    keyboardMix = KeyboardStick.initial()
    manualAxes = noManualAxes()
    instructorMemory = MouseAimInstructor.initialMemory()
    jet:setCrashed(true)
    jet:setPose(frozenState)
    spawnExplosion(contactPositionMeters)
end

local function stepAcceleration(previousTelemetry: Types.Telemetry?, telemetry: Types.Telemetry): number
    if previousTelemetry == nil then
        return 0
    end
    return (telemetry.airspeed - previousTelemetry.airspeed) / Simulator.TIMESTEP
end

local function onStep(result: Types.StepResult): boolean
    local fromMeters = stepStartState.position
    local toMeters = result.state.position
    local hit =
        Collision.sweep(fromMeters, toMeters, stepStartState.orientation, F16.collisionBox, collisionIgnore)
    if hit then
        crash(stepStartState, jetPositionAtContact(fromMeters, toMeters, hit))
        return false
    end
    if result.state.airframe.destroyed then
        crash(result.state, result.state.position)
        return false
    end
    alongTrackAccelerationMetersPerSecondSquared = stepAcceleration(latestTelemetry, result.telemetry)
    previousState = stepStartState
    stepStartState = result.state
    latestTelemetry = result.telemetry
    return true
end

local function stickInputs(frameSeconds: number): Types.StickInputs
    local keys = input:keyStates()
    local instructorInputs
    instructorInputs, instructorMemory = MouseAimInstructor.compute(
        currentState,
        input:aimDirection(),
        input:throttle(),
        input:airbrakeHeld(),
        F16,
        instructorMemory
    )
    local blended
    keyboardMix, blended = KeyboardStick.mix(keyboardMix, keys, instructorInputs, frameSeconds)
    manualAxes = KeyboardStick.heldAxes(keys)
    return {
        pitch = blended.pitch,
        roll = blended.roll,
        yaw = blended.yaw,
        throttle = instructorInputs.throttle,
        airbrake = instructorInputs.airbrake,
    }
end

local function simulateFrame(frameSeconds: number)
    local inputs = stickInputs(frameSeconds)
    stepStartState = currentState
    local finalState, alpha = Simulator.advance(
        stepper,
        currentState,
        frameSeconds,
        inputs,
        F16,
        latestProximity.distanceMeters,
        onStep
    )
    if crashSecondsRemaining then
        return
    end
    currentState = finalState
    jet:setInterpolatedPose(previousState, currentState, alpha)
end

local function onInputStep(frameSeconds: number)
    input:update(frameSeconds, workspace.CurrentCamera.CFrame.UpVector)
end

local function respawnUnderCover(fadeInSeconds: number, warmUpSeconds: number, message: string)
    coverState = "holding"
    LoadingCover.fadeIn(fadeInSeconds, message)
    respawn()
    task.wait(warmUpSeconds)
    input:reset(Quat.forward(AIR_START_HEADING))
    coverState = "revealing"
    LoadingCover.fadeOut(COVER_FADE_OUT_SECONDS)
    coverState = "open"
end

local function startResetCover()
    if coverState ~= "open" then
        return
    end
    coverState = "holding"
    task.spawn(respawnUnderCover, COVER_FADE_IN_SECONDS, RESET_WARM_UP_SECONDS, RESET_COVER_MESSAGE)
end

local function onFlightStep(frameSeconds: number)
    if coverState == "holding" then
        return
    end
    if coverState == "open" and input:consumeRestart() then
        startResetCover()
        return
    end
    local remaining = crashSecondsRemaining
    if remaining then
        local stillRemaining = remaining - frameSeconds
        crashSecondsRemaining = stillRemaining
        if stillRemaining <= 0 then
            startResetCover()
        end
        return
    end
    sampleProximityWhenDue(frameSeconds)
    simulateFrame(frameSeconds)
end

local function switchCameraView()
    if cameraView == "chase" then
        cameraView = "cockpit"
        cockpitCamera:reset()
    else
        cameraView = "chase"
        chaseCamera:reset()
    end
end

local function updateActiveCamera(jetPivot: CFrame, frameSeconds: number)
    if input:consumeViewToggle() then
        switchCameraView()
    end
    if cameraView == "cockpit" then
        cockpitCamera:update(jetPivot, input:aimOrientation(), frameSeconds)
    else
        chaseCamera:update(jetPivot.Position, input:aimOrientation(), frameSeconds)
    end
end

local function onCameraStep(frameSeconds: number)
    local telemetry = latestTelemetry
    local mach = if telemetry then telemetry.mach else 0
    local airspeedMetersPerSecond = if telemetry then telemetry.airspeed else 0
    local crashed = crashSecondsRemaining ~= nil
    local jetPivot = jet.model:GetPivot()
    speedEffects:update({
        airspeedMetersPerSecond = airspeedMetersPerSecond,
        proximityDistanceMeters = latestProximity.distanceMeters,
        crashed = crashed,
    }, frameSeconds)
    updateActiveCamera(jetPivot, frameSeconds)
    speedFieldOfView:update(mach, alongTrackAccelerationMetersPerSecondSquared, frameSeconds)
end

local function onHudStep(frameSeconds: number)
    local telemetry = latestTelemetry
    if telemetry then
        local jetPivot = jet.model:GetPivot()
        local aimLookVector = WorldSpace.rotationCFrame(input:aimOrientation()).LookVector
        local aimPointStuds = jetPivot.Position + aimLookVector * MARKER_PROJECTION_DISTANCE_STUDS
        local nosePointStuds = jetPivot.Position + jetPivot.LookVector * MARKER_PROJECTION_DISTANCE_STUDS
        hud:update(
            telemetry,
            {
                throttle = input:throttle(),
                airbrake = input:airbrakeHeld(),
                manualAxes = manualAxes,
            },
            currentState.airframe,
            latestProximity,
            frameSeconds,
            jetPivot.Position,
            Viewport.point(workspace.CurrentCamera, aimPointStuds),
            Viewport.point(workspace.CurrentCamera, nosePointStuds)
        )
    end
end

ContentProvider:PreloadAsync({ Lighting, map })
respawn()
RunService:BindToRenderStep(INPUT_RENDER_STEP, INPUT_RENDER_PRIORITY, onInputStep)
RunService:BindToRenderStep(FLIGHT_RENDER_STEP, FLIGHT_RENDER_PRIORITY, onFlightStep)
RunService:BindToRenderStep(CAMERA_RENDER_STEP, CAMERA_RENDER_PRIORITY, onCameraStep)
RunService:BindToRenderStep(HUD_RENDER_STEP, HUD_RENDER_PRIORITY, onHudStep)
respawnUnderCover(0, JOIN_WARM_UP_SECONDS, LoadingCover.JOIN_MESSAGE)
