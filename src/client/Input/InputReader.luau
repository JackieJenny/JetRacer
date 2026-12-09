--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AimOrientation = require(Shared.Control.AimOrientation)
local KeyboardStick = require(Shared.Control.KeyboardStick)
local Quat = require(Shared.Math.Quat)
local Vec3 = require(Shared.Math.Vec3)

local MOUSE_SENSITIVITY_RAD_PER_PIXEL = 0.0025
local THROTTLE_PER_SCROLL_NOTCH = 0.05
local INITIAL_THROTTLE = 0.9
local BOOST_KEY = Enum.KeyCode.LeftShift
local AIRBRAKE_KEY = Enum.KeyCode.Space
local PITCH_DOWN_KEY = Enum.KeyCode.W
local PITCH_UP_KEY = Enum.KeyCode.S
local ROLL_LEFT_KEY = Enum.KeyCode.A
local ROLL_RIGHT_KEY = Enum.KeyCode.D
local YAW_LEFT_KEY = Enum.KeyCode.Q
local YAW_RIGHT_KEY = Enum.KeyCode.E
local RESTART_KEY = Enum.KeyCode.R
local VIEW_TOGGLE_KEY = Enum.KeyCode.V

local InputReader = {}
InputReader.__index = InputReader

export type InputReader = typeof(setmetatable(
    {} :: {
        aim: Quat.Quat,
        throttleSetting: number,
        pendingScrollNotches: number,
        restartRequested: boolean,
        viewToggleRequested: boolean,
        airbrakeKeyHeld: boolean,
        boostKeyHeld: boolean,
        flightKeys: KeyboardStick.KeyStates,
    },
    InputReader
))

local function isTyping(): boolean
    return UserInputService:GetFocusedTextBox() ~= nil
end

local function isKeyHeld(keyCode: Enum.KeyCode): boolean
    return not isTyping() and UserInputService:IsKeyDown(keyCode)
end

local function readFlightKeys(): KeyboardStick.KeyStates
    return {
        pitchDown = isKeyHeld(PITCH_DOWN_KEY),
        pitchUp = isKeyHeld(PITCH_UP_KEY),
        rollLeft = isKeyHeld(ROLL_LEFT_KEY),
        rollRight = isKeyHeld(ROLL_RIGHT_KEY),
        yawLeft = isKeyHeld(YAW_LEFT_KEY),
        yawRight = isKeyHeld(YAW_RIGHT_KEY),
    }
end

function InputReader.new(): InputReader
    local self = setmetatable({
        aim = Quat.identity,
        throttleSetting = INITIAL_THROTTLE,
        pendingScrollNotches = 0,
        restartRequested = false,
        viewToggleRequested = false,
        airbrakeKeyHeld = false,
        boostKeyHeld = false,
        flightKeys = readFlightKeys(),
    }, InputReader)
    UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
        if gameProcessedEvent then
            return
        end
        if input.KeyCode == RESTART_KEY then
            self.restartRequested = true
        elseif input.KeyCode == VIEW_TOGGLE_KEY then
            self.viewToggleRequested = true
        end
    end)
    UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessedEvent: boolean)
        if not gameProcessedEvent and input.UserInputType == Enum.UserInputType.MouseWheel then
            self.pendingScrollNotches += input.Position.Z
        end
    end)
    return self
end

function InputReader.reset(self: InputReader, aimDirection: Vec3.Vec3)
    self.aim = AimOrientation.fromDirection(aimDirection)
    self.throttleSetting = INITIAL_THROTTLE
    self.pendingScrollNotches = 0
    self.restartRequested = false
end

function InputReader.update(self: InputReader, frameSeconds: number, viewUp: Vector3)
    UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
    local mouseDelta = UserInputService:GetMouseDelta()
    local rotatedAim = AimOrientation.rotateByMouseInView(
        self.aim,
        mouseDelta.X,
        mouseDelta.Y,
        MOUSE_SENSITIVITY_RAD_PER_PIXEL,
        Vec3.new(viewUp.X, viewUp.Y, viewUp.Z)
    )
    self.aim = AimOrientation.relevel(rotatedAim, frameSeconds)

    self.airbrakeKeyHeld = isKeyHeld(AIRBRAKE_KEY)
    self.boostKeyHeld = isKeyHeld(BOOST_KEY)
    self.flightKeys = readFlightKeys()
    self.throttleSetting =
        math.clamp(self.throttleSetting + self.pendingScrollNotches * THROTTLE_PER_SCROLL_NOTCH, 0, 1)
    self.pendingScrollNotches = 0
end

function InputReader.aimOrientation(self: InputReader): Quat.Quat
    return self.aim
end

function InputReader.aimDirection(self: InputReader): Vec3.Vec3
    return AimOrientation.direction(self.aim)
end

function InputReader.throttle(self: InputReader): number
    return self.throttleSetting
end

function InputReader.airbrakeHeld(self: InputReader): boolean
    return self.airbrakeKeyHeld
end

function InputReader.boosting(self: InputReader): boolean
    return self.boostKeyHeld
end

function InputReader.keyStates(self: InputReader): KeyboardStick.KeyStates
    return self.flightKeys
end

function InputReader.consumeRestart(self: InputReader): boolean
    local requested = self.restartRequested
    self.restartRequested = false
    return requested
end

function InputReader.consumeViewToggle(self: InputReader): boolean
    local requested = self.viewToggleRequested
    self.viewToggleRequested = false
    return requested
end

return InputReader
