--!strict
local TestKit = require("../TestKit")
local Vec3 = require("../../src/shared/Math/Vec3")

local function expectVec3Near(actual: Vec3.Vec3, expected: Vec3.Vec3, tolerance: number)
    TestKit.expectNear(actual.x, expected.x, tolerance)
    TestKit.expectNear(actual.y, expected.y, tolerance)
    TestKit.expectNear(actual.z, expected.z, tolerance)
end

local unitX = Vec3.new(1, 0, 0)
local unitY = Vec3.new(0, 1, 0)
local unitZ = Vec3.new(0, 0, 1)

TestKit.test("cross of x and y is z", function()
    expectVec3Near(Vec3.cross(unitX, unitY), unitZ, 0)
end)

TestKit.test("cross is anticommutative", function()
    local a = Vec3.new(1, 2, 3)
    local b = Vec3.new(-4, 5, 0.5)
    expectVec3Near(Vec3.cross(a, b), Vec3.scale(Vec3.cross(b, a), -1), 1e-12)
end)

TestKit.test("normalize of zero returns the fallback", function()
    expectVec3Near(Vec3.normalize(Vec3.zero, unitY), unitY, 0)
end)

TestKit.test("normalize of a tiny vector returns the fallback", function()
    expectVec3Near(Vec3.normalize(Vec3.new(1e-10, 0, 0), unitY), unitY, 0)
end)

TestKit.test("normalize produces unit length", function()
    local normalized = Vec3.normalize(Vec3.new(3, 4, 12), unitY)
    TestKit.expectNear(Vec3.length(normalized), 1, 1e-12)
    expectVec3Near(normalized, Vec3.new(3 / 13, 4 / 13, 12 / 13), 1e-12)
end)

TestKit.test("add, sub and scale are componentwise", function()
    local a = Vec3.new(1, 2, 3)
    local b = Vec3.new(4, -5, 6)
    expectVec3Near(Vec3.add(a, b), Vec3.new(5, -3, 9), 0)
    expectVec3Near(Vec3.sub(a, b), Vec3.new(-3, 7, -3), 0)
    expectVec3Near(Vec3.scale(a, 2), Vec3.new(2, 4, 6), 0)
end)

TestKit.test("dot and length", function()
    TestKit.expectNear(Vec3.dot(Vec3.new(1, 2, 3), Vec3.new(4, -5, 6)), 12, 0)
    TestKit.expectNear(Vec3.length(Vec3.new(2, 3, 6)), 7, 1e-12)
end)

TestKit.test("operations do not mutate their inputs", function()
    local a = Vec3.new(1, 2, 3)
    Vec3.add(a, a)
    Vec3.scale(a, 5)
    Vec3.normalize(a, unitY)
    expectVec3Near(a, Vec3.new(1, 2, 3), 0)
end)
