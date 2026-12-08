--!strict
local KeyboardStick = {}

export type KeyStates = {
    pitchDown: boolean,
    pitchUp: boolean,
    rollLeft: boolean,
    rollRight: boolean,
    yawLeft: boolean,
    yawRight: boolean,
}

export type AxisState = {
    pitch: number,
    roll: number,
    yaw: number,
}

local RAMP_UNITS_PER_SECOND = 4
local RETURN_UNITS_PER_SECOND = 6

local function keyTarget(negativeHeld: boolean, positiveHeld: boolean): number
    return (if positiveHeld then 1 else 0) - (if negativeHeld then 1 else 0)
end

local function moveToward(value: number, target: number, maxDelta: number): number
    local gap = target - value
    if math.abs(gap) <= maxDelta then
        return target
    end
    return value + math.sign(gap) * maxDelta
end

local function advanceAxis(
    value: number,
    negativeHeld: boolean,
    positiveHeld: boolean,
    frameSeconds: number
): number
    local target = keyTarget(negativeHeld, positiveHeld)
    local rate = if negativeHeld or positiveHeld then RAMP_UNITS_PER_SECOND else RETURN_UNITS_PER_SECOND
    return moveToward(value, target, rate * frameSeconds)
end

function KeyboardStick.initial(): AxisState
    return { pitch = 0, roll = 0, yaw = 0 }
end

function KeyboardStick.advance(axes: AxisState, keys: KeyStates, frameSeconds: number): AxisState
    return {
        pitch = advanceAxis(axes.pitch, keys.pitchDown, keys.pitchUp, frameSeconds),
        roll = advanceAxis(axes.roll, keys.rollLeft, keys.rollRight, frameSeconds),
        yaw = advanceAxis(axes.yaw, keys.yawLeft, keys.yawRight, frameSeconds),
    }
end

function KeyboardStick.isManual(keys: KeyStates): boolean
    return keys.pitchDown or keys.pitchUp or keys.rollLeft or keys.rollRight or keys.yawLeft or keys.yawRight
end

return KeyboardStick
