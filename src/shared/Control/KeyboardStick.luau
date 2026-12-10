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

export type AxisValues = {
    pitch: number,
    roll: number,
    yaw: number,
}

export type AxisMix = {
    keyValue: number,
    authority: number,
    held: boolean,
    lastOutput: number,
    releaseHoldSecondsRemaining: number,
}

export type MixState = {
    pitch: AxisMix,
    roll: AxisMix,
    yaw: AxisMix,
}

export type HeldAxes = {
    pitch: boolean,
    roll: boolean,
    yaw: boolean,
}

local KEY_RAMP_UNITS_PER_SECOND = 4
local KEY_RETURN_UNITS_PER_SECOND = 6
local AUTHORITY_RELEASE_UNITS_PER_SECOND = 6
local FULL_AUTHORITY = 1
local ROLL_BANK_HOLD_SECONDS = 0.75
local NO_RELEASE_HOLD_SECONDS = 0
local NO_AUTHORITY = 0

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

local function initialAxis(): AxisMix
    return {
        keyValue = 0,
        authority = NO_AUTHORITY,
        held = false,
        lastOutput = 0,
        releaseHoldSecondsRemaining = NO_RELEASE_HOLD_SECONDS,
    }
end

local function heldAxisMix(
    previous: AxisMix,
    target: number,
    frameSeconds: number,
    releaseHoldSeconds: number
): AxisMix
    local startingKeyValue = if previous.held then previous.keyValue else previous.lastOutput
    return {
        keyValue = moveToward(startingKeyValue, target, KEY_RAMP_UNITS_PER_SECOND * frameSeconds),
        authority = FULL_AUTHORITY,
        held = true,
        lastOutput = previous.lastOutput,
        releaseHoldSecondsRemaining = releaseHoldSeconds,
    }
end

local function releasedAxisMix(previous: AxisMix, frameSeconds: number): AxisMix
    local holdSecondsSpent = math.min(previous.releaseHoldSecondsRemaining, frameSeconds)
    local fadeSeconds = frameSeconds - holdSecondsSpent
    return {
        keyValue = moveToward(previous.keyValue, 0, KEY_RETURN_UNITS_PER_SECOND * frameSeconds),
        authority = moveToward(
            previous.authority,
            NO_AUTHORITY,
            AUTHORITY_RELEASE_UNITS_PER_SECOND * fadeSeconds
        ),
        held = false,
        lastOutput = previous.lastOutput,
        releaseHoldSecondsRemaining = previous.releaseHoldSecondsRemaining - holdSecondsSpent,
    }
end

local function blendedOutput(axis: AxisMix, instructorValue: number): number
    if axis.authority == NO_AUTHORITY then
        return instructorValue
    end
    return instructorValue * (FULL_AUTHORITY - axis.authority) + axis.keyValue * axis.authority
end

local function mixAxis(
    previous: AxisMix,
    negativeHeld: boolean,
    positiveHeld: boolean,
    instructorValue: number,
    frameSeconds: number,
    releaseHoldSeconds: number
): (AxisMix, number)
    local advanced = if negativeHeld or positiveHeld
        then heldAxisMix(previous, keyTarget(negativeHeld, positiveHeld), frameSeconds, releaseHoldSeconds)
        else releasedAxisMix(previous, frameSeconds)
    local output = blendedOutput(advanced, instructorValue)
    advanced.lastOutput = output
    return advanced, output
end

function KeyboardStick.initial(): MixState
    return { pitch = initialAxis(), roll = initialAxis(), yaw = initialAxis() }
end

function KeyboardStick.mix(
    state: MixState,
    keys: KeyStates,
    instructor: AxisValues,
    frameSeconds: number
): (MixState, AxisValues)
    local pitchMix, pitchOutput = mixAxis(
        state.pitch,
        keys.pitchDown,
        keys.pitchUp,
        instructor.pitch,
        frameSeconds,
        NO_RELEASE_HOLD_SECONDS
    )
    local rollMix, rollOutput = mixAxis(
        state.roll,
        keys.rollLeft,
        keys.rollRight,
        instructor.roll,
        frameSeconds,
        ROLL_BANK_HOLD_SECONDS
    )
    local yawMix, yawOutput =
        mixAxis(state.yaw, keys.yawLeft, keys.yawRight, instructor.yaw, frameSeconds, NO_RELEASE_HOLD_SECONDS)
    return { pitch = pitchMix, roll = rollMix, yaw = yawMix }, {
        pitch = pitchOutput,
        roll = rollOutput,
        yaw = yawOutput,
    }
end

function KeyboardStick.heldAxes(keys: KeyStates): HeldAxes
    return {
        pitch = keys.pitchDown or keys.pitchUp,
        roll = keys.rollLeft or keys.rollRight,
        yaw = keys.yawLeft or keys.yawRight,
    }
end

return KeyboardStick
