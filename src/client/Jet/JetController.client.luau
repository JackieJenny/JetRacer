--!strict
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CollisionGroups = require(Shared.CollisionGroups)
local F16 = require(Shared.Aircraft.F16)
local KeyboardStick = require(Shared.Control.KeyboardStick)
local MouseAimInstructor = require(Shared.Control.MouseAimInstructor)
local Quat = require(Shared.Math.Quat)
local Simulator = require(Shared.FlightModel.Simulator)
local Types = require(Shared.Types)
local Units = require(Shared.Units)
local Vec3 = require(Shared.Math.Vec3)

local Client = script.Parent.Parent
local ChaseCamera = require(Client.Camera.ChaseCamera)
local Collision = require(script.Parent.Collision)
local Hud = require(Client.UI.Hud)
local InputReader = require(Client.Input.InputReader)
local JetModel = require(script.Parent.JetModel)
local ProximitySensor = require(script.Parent.ProximitySensor)
local WorldSpace = require(script.Parent.WorldSpace)

local AIR_START_POSITION_METERS = Vec3.new(0, 400, 6000)
local AIR_START_HEADING = Quat.identity
local AIR_START_AIRSPEED_METERS_PER_SECOND = 250
local CRASH_DISPLAY_SECONDS = 2
local EXPLOSION_BLAST_RADIUS_STUDS = 20
local MARKER_PROJECTION_DISTANCE_STUDS = Units.metersToStuds(2000)
local PROXIMITY_SAMPLES_PER_SECOND = 30
local PROXIMITY_SAMPLE_INTERVAL_SECONDS = 1 / PROXIMITY_SAMPLES_PER_SECOND

local TEST_AREA_NAME = "TestArea"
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

local function waitForTestArea()
    local waitedSeconds = 0
    while workspace:WaitForChild(TEST_AREA_NAME, WORLD_WAIT_WARNING_SECONDS) == nil do
        waitedSeconds += WORLD_WAIT_WARNING_SECONDS
        warn(
            string.format(
                "JetController still waiting for workspace.%s after %d s",
                TEST_AREA_NAME,
                waitedSeconds
            )
        )
    end
end

waitForCollisionGroup()
waitForTestArea()

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
local jet = JetModel.new()
local input = InputReader.new()
local collisionIgnore: { Instance } = { jet.model }
local chaseCamera = ChaseCamera.new(workspace.CurrentCamera)
local hud = Hud.new(playerGui, collisionIgnore, F16.airframe)
local proximitySensor = ProximitySensor.new(collisionIgnore, F16.airframe.proximityRangeMeters)

local stepper = Simulator.newStepper()
local previousState: Types.FlightState
local currentState: Types.FlightState
local stepStartState: Types.FlightState
local crashSecondsRemaining: number? = nil
local latestTelemetry: Types.Telemetry? = nil
local latestProximity: ProximitySensor.ProximityReading
local secondsSinceProximitySample = 0
local keyboardAxes = KeyboardStick.initial()
local manualFlight = false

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
    hud:resetAirframeDisplay()
    input:reset(Quat.forward(AIR_START_HEADING))
    chaseCamera:reset()
    jet:setCrashed(false)
    jet:setPose(currentState)
    secondsSinceProximitySample = 0
    keyboardAxes = KeyboardStick.initial()
    manualFlight = false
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
    manualFlight = false
    jet:setCrashed(true)
    jet:setPose(frozenState)
    spawnExplosion(contactPositionMeters)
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
    previousState = stepStartState
    stepStartState = result.state
    latestTelemetry = result.telemetry
    return true
end

local function stickInputs(frameSeconds: number): Types.StickInputs
    local keys = input:keyStates()
    keyboardAxes = KeyboardStick.advance(keyboardAxes, keys, frameSeconds)
    manualFlight = KeyboardStick.isManual(keys)
    if manualFlight then
        return {
            pitch = keyboardAxes.pitch,
            roll = keyboardAxes.roll,
            yaw = keyboardAxes.yaw,
            throttle = input:throttle(),
            limiterOverride = input:overrideHeld(),
        }
    end
    return MouseAimInstructor.compute(
        currentState,
        input:aimDirection(),
        input:throttle(),
        input:overrideHeld(),
        F16
    )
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
    input:update(frameSeconds)
end

local function onFlightStep(frameSeconds: number)
    if input:consumeRestart() then
        respawn()
        return
    end
    local remaining = crashSecondsRemaining
    if remaining then
        local stillRemaining = remaining - frameSeconds
        crashSecondsRemaining = stillRemaining
        if stillRemaining <= 0 then
            respawn()
        end
        return
    end
    sampleProximityWhenDue(frameSeconds)
    simulateFrame(frameSeconds)
end

local function onCameraStep(frameSeconds: number)
    local mach = if latestTelemetry then latestTelemetry.mach else 0
    chaseCamera:update(jet.model:GetPivot().Position, input:aimOrientation(), mach, frameSeconds)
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
            { throttle = input:throttle(), limiterOverride = input:overrideHeld(), manual = manualFlight },
            currentState.engineSpool,
            currentState.airframe,
            latestProximity,
            frameSeconds,
            jetPivot.Position,
            chaseCamera:viewportPoint(aimPointStuds),
            chaseCamera:viewportPoint(nosePointStuds)
        )
    end
end

respawn()
RunService:BindToRenderStep(INPUT_RENDER_STEP, INPUT_RENDER_PRIORITY, onInputStep)
RunService:BindToRenderStep(FLIGHT_RENDER_STEP, FLIGHT_RENDER_PRIORITY, onFlightStep)
RunService:BindToRenderStep(CAMERA_RENDER_STEP, CAMERA_RENDER_PRIORITY, onCameraStep)
RunService:BindToRenderStep(HUD_RENDER_STEP, HUD_RENDER_PRIORITY, onHudStep)
