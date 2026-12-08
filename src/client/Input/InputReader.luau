--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AimOrientation = require(Shared.Control.AimOrientation)
local KeyboardStick = require(Shared.Control.KeyboardStick)
local Quat = require(Shared.Math.Quat)
local Vec3 = require(Shared.Math.Vec3)

local MOUSE_SENSITIVITY_RAD_PER_PIXEL = 0.0025
local THROTTLE_RATE_PER_SECOND = 0.5
local INITIAL_THROTTLE = 0.9
local THROTTLE_UP_KEY = Enum.KeyCode.LeftShift
local THROTTLE_DOWN_KEY = Enum.KeyCode.LeftControl
local LIMITER_OVERRIDE_KEY = Enum.KeyCode.Space
local PITCH_DOWN_KEY = Enum.KeyCode.W
local PITCH_UP_KEY = Enum.KeyCode.S
local ROLL_LEFT_KEY = Enum.KeyCode.A
local ROLL_RIGHT_KEY = Enum.KeyCode.D
local YAW_LEFT_KEY = Enum.KeyCode.Q
local YAW_RIGHT_KEY = Enum.KeyCode.E
local RESTART_KEY = Enum.KeyCode.R

local InputReader = {}
InputReader.__index = InputReader

export type InputReader = typeof(setmetatable(
    {} :: {
        aim: Quat.Quat,
        throttleSetting: number,
        restartRequested: boolean,
        limiterOverrideHeld: boolean,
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
        restartRequested = false,
        limiterOverrideHeld = false,
        flightKeys = readFlightKeys(),
    }, InputReader)
    UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
        if not gameProcessedEvent and input.KeyCode == RESTART_KEY then
            self.restartRequested = true
        end
    end)
    return self
end

function InputReader.reset(self: InputReader, aimDirection: Vec3.Vec3)
    self.aim = AimOrientation.fromDirection(aimDirection)
    self.throttleSetting = INITIAL_THROTTLE
end

function InputReader.update(self: InputReader, frameSeconds: number)
    UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
    local mouseDelta = UserInputService:GetMouseDelta()
    local rotatedAim =
        AimOrientation.rotateByMouse(self.aim, mouseDelta.X, mouseDelta.Y, MOUSE_SENSITIVITY_RAD_PER_PIXEL)
    self.aim = AimOrientation.relevel(rotatedAim, frameSeconds)

    local throttleDirection = (if isKeyHeld(THROTTLE_UP_KEY) then 1 else 0)
        - (if isKeyHeld(THROTTLE_DOWN_KEY) then 1 else 0)
    self.limiterOverrideHeld = isKeyHeld(LIMITER_OVERRIDE_KEY)
    self.flightKeys = readFlightKeys()
    self.throttleSetting =
        math.clamp(self.throttleSetting + throttleDirection * THROTTLE_RATE_PER_SECOND * frameSeconds, 0, 1)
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

function InputReader.overrideHeld(self: InputReader): boolean
    return self.limiterOverrideHeld
end

function InputReader.keyStates(self: InputReader): KeyboardStick.KeyStates
    return self.flightKeys
end

function InputReader.consumeRestart(self: InputReader): boolean
    local requested = self.restartRequested
    self.restartRequested = false
    return requested
end

return InputReader
