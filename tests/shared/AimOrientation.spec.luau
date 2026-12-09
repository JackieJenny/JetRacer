--!strict
local TestKit = require("../TestKit")
local AimOrientation = require("../../src/shared/Control/AimOrientation")
local Quat = require("../../src/shared/Math/Quat")
local Vec3 = require("../../src/shared/Math/Vec3")

local SENSITIVITY_RAD_PER_PIXEL = 0.0025
local FRAME_SECONDS = 1 / 60
local WORLD_UP = Vec3.new(0, 1, 0)
local WORLD_FORWARD = Vec3.new(0, 0, -1)
local BODY_FORWARD_AXIS = Vec3.new(0, 0, -1)

local function expectVec3Near(actual: Vec3.Vec3, expected: Vec3.Vec3, tolerance: number)
    TestKit.expectNear(actual.x, expected.x, tolerance)
    TestKit.expectNear(actual.y, expected.y, tolerance)
    TestKit.expectNear(actual.z, expected.z, tolerance)
end

local function expectQuatFinite(aim: Quat.Quat)
    TestKit.expectFinite(aim.w, "w")
    TestKit.expectFinite(aim.x, "x")
    TestKit.expectFinite(aim.y, "y")
    TestKit.expectFinite(aim.z, "z")
end

local function directionFromYawPitch(yawRad: number, pitchRad: number): Vec3.Vec3
    return Vec3.new(
        -math.sin(yawRad) * math.cos(pitchRad),
        math.sin(pitchRad),
        -math.cos(yawRad) * math.cos(pitchRad)
    )
end

local function rollErrorRad(aim: Quat.Quat): number
    local worldUpLocal = Quat.inverseRotate(aim, WORLD_UP)
    return math.atan2(worldUpLocal.x, worldUpLocal.y)
end

local function rolledAboutForward(aim: Quat.Quat, rollRad: number): Quat.Quat
    return Quat.multiply(aim, Quat.fromAxisAngle(BODY_FORWARD_AXIS, rollRad))
end

local function angleBetween(a: Vec3.Vec3, b: Vec3.Vec3): number
    return math.atan2(Vec3.length(Vec3.cross(a, b)), Vec3.dot(a, b))
end

TestKit.test("aim built from world forward looks forward with no roll", function()
    local aim = AimOrientation.fromDirection(WORLD_FORWARD)
    expectVec3Near(AimOrientation.direction(aim), WORLD_FORWARD, 1e-12)
    expectVec3Near(Quat.up(aim), WORLD_UP, 1e-12)
end)

TestKit.test("directions round trip through a level aim orientation", function()
    local directions = {
        WORLD_FORWARD,
        Vec3.normalize(Vec3.new(1, 0.5, -1), Vec3.zero),
        Vec3.normalize(Vec3.new(-2, -1, 3), Vec3.zero),
        Vec3.new(1, 0, 0),
        Vec3.new(0, 0, 1),
    }
    for _, direction in directions do
        local aim = AimOrientation.fromDirection(direction)
        expectVec3Near(AimOrientation.direction(aim), direction, 1e-12)
        TestKit.expectNear(rollErrorRad(aim), 0, 1e-12)
    end
end)

TestKit.test("mouse yaw then pitch from a level aim matches world yaw and pitch", function()
    local aim = AimOrientation.fromDirection(WORLD_FORWARD)
    local rotated = AimOrientation.rotateByMouse(aim, 100, -40, SENSITIVITY_RAD_PER_PIXEL)
    local expected = directionFromYawPitch(-100 * SENSITIVITY_RAD_PER_PIXEL, 40 * SENSITIVITY_RAD_PER_PIXEL)
    expectVec3Near(AimOrientation.direction(rotated), expected, 1e-12)
end)

TestKit.test("mouse right turns the aim toward world right and mouse up raises it", function()
    local aim = AimOrientation.fromDirection(WORLD_FORWARD)
    local right =
        AimOrientation.direction(AimOrientation.rotateByMouse(aim, 100, 0, SENSITIVITY_RAD_PER_PIXEL))
    TestKit.expectTrue(right.x > 0, "aim moved toward +X")
    TestKit.expectNear(right.y, 0, 1e-12)
    local up = AimOrientation.direction(AimOrientation.rotateByMouse(aim, 0, -40, SENSITIVITY_RAD_PER_PIXEL))
    TestKit.expectTrue(up.y > 0, "aim moved up")
    TestKit.expectNear(up.x, 0, 1e-12)
end)

TestKit.test("equal and opposite mouse moves return the aim to where it started", function()
    local start = AimOrientation.rotateByMouse(
        AimOrientation.fromDirection(Vec3.normalize(Vec3.new(0.3, 0.4, -1), Vec3.zero)),
        57,
        -23,
        SENSITIVITY_RAD_PER_PIXEL
    )
    local yawedBack = AimOrientation.rotateByMouse(
        AimOrientation.rotateByMouse(start, 240, 0, SENSITIVITY_RAD_PER_PIXEL),
        -240,
        0,
        SENSITIVITY_RAD_PER_PIXEL
    )
    expectVec3Near(AimOrientation.direction(yawedBack), AimOrientation.direction(start), 1e-12)
    local pitchedBack = AimOrientation.rotateByMouse(
        AimOrientation.rotateByMouse(start, 0, -300, SENSITIVITY_RAD_PER_PIXEL),
        0,
        300,
        SENSITIVITY_RAD_PER_PIXEL
    )
    expectVec3Near(AimOrientation.direction(pitchedBack), AimOrientation.direction(start), 1e-12)
end)

TestKit.test("dragging up carries the aim through vertical and over the top continuously", function()
    local aim = AimOrientation.fromDirection(WORLD_FORWARD)
    local dragUpPixelsPerFrame = -10
    local maxStepRad = -dragUpPixelsPerFrame * SENSITIVITY_RAD_PER_PIXEL
    local previousDirection = AimOrientation.direction(aim)
    local highestUpComponent = -1
    local wentOverTheTop = false
    for _ = 1, 200 do
        aim = AimOrientation.rotateByMouse(aim, 0, dragUpPixelsPerFrame, SENSITIVITY_RAD_PER_PIXEL)
        aim = AimOrientation.relevel(aim, FRAME_SECONDS)
        expectQuatFinite(aim)
        local direction = AimOrientation.direction(aim)
        TestKit.expectTrue(
            angleBetween(previousDirection, direction) <= maxStepRad + 1e-9,
            "direction continuous"
        )
        highestUpComponent = math.max(highestUpComponent, direction.y)
        if direction.z > 0.5 and direction.y > 0 then
            wentOverTheTop = true
        end
        previousDirection = direction
    end
    TestKit.expectTrue(highestUpComponent > 0.999, "aim passed through vertical")
    TestKit.expectTrue(wentOverTheTop, "aim continued over the top toward world back")
end)

TestKit.test("pure pitch drag of half a turn points the aim straight back", function()
    local aim = AimOrientation.fromDirection(WORLD_FORWARD)
    local halfTurnPixels = math.pi / SENSITIVITY_RAD_PER_PIXEL
    local overTheTop = AimOrientation.rotateByMouse(aim, 0, -halfTurnPixels, SENSITIVITY_RAD_PER_PIXEL)
    expectVec3Near(AimOrientation.direction(overTheTop), Vec3.new(0, 0, 1), 1e-12)
end)

TestKit.test("relevel removes roll with a one second time constant and keeps the direction", function()
    local level = AimOrientation.fromDirection(directionFromYawPitch(0.7, math.rad(20)))
    local initialRollRad = math.rad(60)
    local aim = rolledAboutForward(level, initialRollRad)
    local startRoll = math.abs(rollErrorRad(aim))
    TestKit.expectNear(startRoll, initialRollRad, 1e-9)
    local framesPerSecond = math.round(1 / FRAME_SECONDS)
    for _ = 1, framesPerSecond do
        aim = AimOrientation.relevel(aim, FRAME_SECONDS)
    end
    local expectedAfterOneTimeConstant = initialRollRad
        * math.exp(-1 / AimOrientation.RELEVEL_TIME_CONSTANT_SECONDS)
    TestKit.expectNear(math.abs(rollErrorRad(aim)), expectedAfterOneTimeConstant, 1e-9)
    for _ = 1, 5 * framesPerSecond do
        aim = AimOrientation.relevel(aim, FRAME_SECONDS)
    end
    TestKit.expectTrue(math.abs(rollErrorRad(aim)) < math.rad(0.5), "roll converged to level")
    expectVec3Near(AimOrientation.direction(aim), AimOrientation.direction(level), 1e-9)
end)

TestKit.test("relevel is frame rate independent", function()
    local start = rolledAboutForward(AimOrientation.fromDirection(WORLD_FORWARD), math.rad(45))
    local at30 = start
    for _ = 1, 30 do
        at30 = AimOrientation.relevel(at30, 1 / 30)
    end
    local at240 = start
    for _ = 1, 240 do
        at240 = AimOrientation.relevel(at240, 1 / 240)
    end
    TestKit.expectNear(rollErrorRad(at30), rollErrorRad(at240), 1e-9)
end)

TestKit.test("relevel fades out smoothly near vertical", function()
    local nearlyUp = AimOrientation.fromDirection(directionFromYawPitch(0, math.rad(89)))
    local aim = rolledAboutForward(nearlyUp, math.rad(90))
    local rolled = AimOrientation.relevel(aim, FRAME_SECONDS)
    local rollChangeRad = math.abs(rollErrorRad(rolled) - rollErrorRad(aim))
    TestKit.expectTrue(rollChangeRad < math.rad(0.05), "almost no relevel one degree from vertical")
end)

TestKit.test("straight up aim stays finite through relevel and mouse moves", function()
    local aim = AimOrientation.fromDirection(WORLD_UP)
    expectQuatFinite(aim)
    expectVec3Near(AimOrientation.direction(aim), WORLD_UP, 1e-12)
    local rolled = rolledAboutForward(aim, math.rad(70))
    for _ = 1, 600 do
        rolled = AimOrientation.relevel(rolled, FRAME_SECONDS)
        expectQuatFinite(rolled)
    end
    expectVec3Near(AimOrientation.direction(rolled), WORLD_UP, 1e-12)
    local moved = AimOrientation.rotateByMouse(rolled, 30, -30, SENSITIVITY_RAD_PER_PIXEL)
    expectQuatFinite(moved)
    TestKit.expectNear(Vec3.length(AimOrientation.direction(moved)), 1, 1e-12)
end)

TestKit.test("aim stays a unit rotation after many mouse sweeps", function()
    local aim = AimOrientation.fromDirection(WORLD_FORWARD)
    for frame = 1, 100000 do
        aim = AimOrientation.rotateByMouse(
            aim,
            37,
            if frame % 2 == 0 then -19 else 23,
            SENSITIVITY_RAD_PER_PIXEL
        )
        aim = AimOrientation.relevel(aim, FRAME_SECONDS)
    end
    TestKit.expectNear(math.sqrt(aim.w * aim.w + aim.x * aim.x + aim.y * aim.y + aim.z * aim.z), 1, 1e-12)
end)

local MOUSE_STEP_PIXELS = 10
local VIEW_ROLLED_RIGHT_UP = Vec3.new(1, 0, 0)

TestKit.test("mouse in an unrolled view moves the aim exactly as plain mouse rotation does", function()
    local aim = AimOrientation.fromDirection(directionFromYawPitch(math.rad(20), math.rad(10)))
    local plain = AimOrientation.rotateByMouse(aim, 7, -4, SENSITIVITY_RAD_PER_PIXEL)
    local inView = AimOrientation.rotateByMouseInView(aim, 7, -4, SENSITIVITY_RAD_PER_PIXEL, Quat.up(aim))
    expectVec3Near(Quat.forward(inView), Quat.forward(plain), 1e-12)
end)

TestKit.test("mouse right in a view rolled right pitches a level aim down", function()
    local aim = AimOrientation.fromDirection(WORLD_FORWARD)
    local rotated = AimOrientation.rotateByMouseInView(
        aim,
        MOUSE_STEP_PIXELS,
        0,
        SENSITIVITY_RAD_PER_PIXEL,
        VIEW_ROLLED_RIGHT_UP
    )
    local stepRadians = MOUSE_STEP_PIXELS * SENSITIVITY_RAD_PER_PIXEL
    expectVec3Near(Quat.forward(rotated), directionFromYawPitch(0, -stepRadians), 1e-12)
end)

TestKit.test("mouse up in a view rolled right turns a level aim toward world right", function()
    local aim = AimOrientation.fromDirection(WORLD_FORWARD)
    local rotated = AimOrientation.rotateByMouseInView(
        aim,
        0,
        -MOUSE_STEP_PIXELS,
        SENSITIVITY_RAD_PER_PIXEL,
        VIEW_ROLLED_RIGHT_UP
    )
    local stepRadians = MOUSE_STEP_PIXELS * SENSITIVITY_RAD_PER_PIXEL
    expectVec3Near(Quat.forward(rotated), directionFromYawPitch(-stepRadians, 0), 1e-12)
end)

TestKit.test("mouse in a view whose up lies along the aim falls back to plain mouse rotation", function()
    local aim = AimOrientation.fromDirection(WORLD_FORWARD)
    local plain = AimOrientation.rotateByMouse(aim, 7, -4, SENSITIVITY_RAD_PER_PIXEL)
    local inView = AimOrientation.rotateByMouseInView(aim, 7, -4, SENSITIVITY_RAD_PER_PIXEL, WORLD_FORWARD)
    expectVec3Near(Quat.forward(inView), Quat.forward(plain), 1e-12)
end)
