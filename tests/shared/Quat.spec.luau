--!strict
local TestKit = require("../TestKit")
local Quat = require("../../src/shared/Math/Quat")
local Vec3 = require("../../src/shared/Math/Vec3")

local unitY = Vec3.new(0, 1, 0)
local forwardAxis = Vec3.new(0, 0, -1)

local function expectVec3Near(actual: Vec3.Vec3, expected: Vec3.Vec3, tolerance: number)
    TestKit.expectNear(actual.x, expected.x, tolerance)
    TestKit.expectNear(actual.y, expected.y, tolerance)
    TestKit.expectNear(actual.z, expected.z, tolerance)
end

local function expectQuatNear(actual: Quat.Quat, expected: Quat.Quat, tolerance: number)
    TestKit.expectNear(actual.w, expected.w, tolerance)
    TestKit.expectNear(actual.x, expected.x, tolerance)
    TestKit.expectNear(actual.y, expected.y, tolerance)
    TestKit.expectNear(actual.z, expected.z, tolerance)
end

TestKit.test("quarter turn about up axis turns forward to world negative x", function()
    local quarterTurn = Quat.fromAxisAngle(unitY, math.pi / 2)
    expectVec3Near(Quat.rotate(quarterTurn, forwardAxis), Vec3.new(-1, 0, 0), 1e-12)
end)

TestKit.test("identity rotation leaves vectors unchanged", function()
    local v = Vec3.new(1, -2, 3)
    expectVec3Near(Quat.rotate(Quat.identity, v), v, 0)
end)

TestKit.test("inverseRotate undoes rotate", function()
    local q = Quat.normalize(Quat.fromAxisAngle(Vec3.new(1, 2, 3), 1.234))
    local v = Vec3.new(-3, 0.5, 7)
    expectVec3Near(Quat.inverseRotate(q, Quat.rotate(q, v)), v, 1e-12)
end)

TestKit.test("multiply composes rotations with the right operand applied first", function()
    local yaw = Quat.fromAxisAngle(unitY, math.pi / 2)
    local pitch = Quat.fromAxisAngle(Vec3.new(1, 0, 0), math.pi / 2)
    local v = Vec3.new(0.3, -0.7, 1.1)
    local composed = Quat.rotate(Quat.multiply(yaw, pitch), v)
    expectVec3Near(composed, Quat.rotate(yaw, Quat.rotate(pitch, v)), 1e-12)
end)

TestKit.test("conjugate is the inverse of a unit quaternion", function()
    local q = Quat.fromAxisAngle(Vec3.new(0, 0, 1), 0.8)
    expectQuatNear(Quat.multiply(q, Quat.conjugate(q)), Quat.identity, 1e-12)
end)

TestKit.test("normalize returns a unit quaternion", function()
    local normalized = Quat.normalize({ w = 2, x = 0, y = 0, z = 0 })
    expectQuatNear(normalized, Quat.identity, 1e-12)
end)

TestKit.test("forward, up and right are rotated roblox axes", function()
    expectVec3Near(Quat.forward(Quat.identity), Vec3.new(0, 0, -1), 0)
    expectVec3Near(Quat.up(Quat.identity), Vec3.new(0, 1, 0), 0)
    expectVec3Near(Quat.right(Quat.identity), Vec3.new(1, 0, 0), 0)
    local quarterTurn = Quat.fromAxisAngle(unitY, math.pi / 2)
    expectVec3Near(Quat.forward(quarterTurn), Vec3.new(-1, 0, 0), 1e-12)
    expectVec3Near(Quat.right(quarterTurn), Vec3.new(0, 0, -1), 1e-12)
    expectVec3Near(Quat.up(quarterTurn), Vec3.new(0, 1, 0), 1e-12)
end)

TestKit.test("integrating body rate for one second matches the axis angle rotation", function()
    local stepCount = 240
    local timeStepSeconds = 1 / stepCount
    local orientation = Quat.identity
    for _ = 1, stepCount do
        orientation = Quat.integrateBodyRate(orientation, Vec3.new(0, 0.5, 0), timeStepSeconds)
    end
    expectQuatNear(orientation, Quat.fromAxisAngle(unitY, 0.5), 1e-6)
end)

TestKit.test("integrating body rate keeps the quaternion normalized", function()
    local orientation = Quat.identity
    for _ = 1, 24000 do
        orientation = Quat.integrateBodyRate(orientation, Vec3.new(1.3, -0.7, 2.1), 1 / 240)
    end
    local norm = math.sqrt(
        orientation.w * orientation.w
            + orientation.x * orientation.x
            + orientation.y * orientation.y
            + orientation.z * orientation.z
    )
    TestKit.expectNear(norm, 1, 1e-12)
end)

TestKit.test("body rate is applied about the body axes", function()
    local yawedBody = Quat.fromAxisAngle(unitY, math.pi / 2)
    local rolled = Quat.integrateBodyRate(yawedBody, Vec3.new(0, 0, -1), 0.1)
    expectVec3Near(Quat.forward(rolled), Quat.forward(yawedBody), 1e-12)
    TestKit.expectTrue(
        Vec3.length(Vec3.sub(Quat.right(rolled), Quat.right(yawedBody))) > 0.05,
        "right axis moved"
    )
end)

TestKit.test("zero body rate returns the same orientation", function()
    local q = Quat.fromAxisAngle(unitY, 0.4)
    expectQuatNear(Quat.integrateBodyRate(q, Vec3.zero, 1 / 240), q, 1e-15)
end)
