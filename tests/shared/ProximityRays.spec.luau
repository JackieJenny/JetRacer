--!strict
local TestKit = require("../TestKit")
local ProximityRays = require("../../src/shared/Control/ProximityRays")
local Quat = require("../../src/shared/Math/Quat")
local Vec3 = require("../../src/shared/Math/Vec3")

local TOLERANCE = 1e-12
local EXPECTED_RAY_COUNT = 10
local WORLD_DOWN = Vec3.new(0, -1, 0)
local BODY_FORWARD_AXIS = Vec3.new(0, 0, -1)

local bankedNinetyDegrees = Quat.fromAxisAngle(BODY_FORWARD_AXIS, math.pi / 2)
local inverted = Quat.fromAxisAngle(BODY_FORWARD_AXIS, math.pi)
local climbingBankedTurn = Quat.normalize(
    Quat.multiply(Quat.fromAxisAngle(Vec3.new(0, 1, 0), 0.7), Quat.fromAxisAngle(Vec3.new(1, -0.4, 0.9), 1.9))
)

local orientationsToCheck: { Quat.Quat } =
    { Quat.identity, bankedNinetyDegrees, inverted, climbingBankedTurn }

local function isNear(actual: Vec3.Vec3, expected: Vec3.Vec3): boolean
    return Vec3.length(Vec3.sub(actual, expected)) <= TOLERANCE
end

local function containsDirection(rays: { ProximityRays.Ray }, expected: Vec3.Vec3): boolean
    for _, ray in rays do
        if isNear(ray.direction, expected) then
            return true
        end
    end
    return false
end

local function straightDownRays(rays: { ProximityRays.Ray }): { ProximityRays.Ray }
    local found: { ProximityRays.Ray } = {}
    for _, ray in rays do
        if ray.isStraightDown then
            table.insert(found, ray)
        end
    end
    return found
end

TestKit.test("returns exactly ten unit-length directions for any orientation", function()
    for _, orientation in orientationsToCheck do
        local rays = ProximityRays.directions(orientation)
        TestKit.expectEqual(#rays, EXPECTED_RAY_COUNT)
        for _, ray in rays do
            TestKit.expectNear(Vec3.length(ray.direction), 1, TOLERANCE)
        end
    end
end)

TestKit.test(
    "exactly one ray is straight down and it points along world negative y for any orientation",
    function()
        for _, orientation in orientationsToCheck do
            local downRays = straightDownRays(ProximityRays.directions(orientation))
            TestKit.expectEqual(#downRays, 1)
            TestKit.expectTrue(isNear(downRays[1].direction, WORLD_DOWN), "straight-down ray is world -Y")
        end
    end
)

TestKit.test("identity orientation includes body forward, up and the forward-down diagonal", function()
    local rays = ProximityRays.directions(Quat.identity)
    TestKit.expectTrue(containsDirection(rays, Vec3.new(0, 0, -1)), "forward")
    TestKit.expectTrue(containsDirection(rays, Vec3.new(0, 1, 0)), "up")
    TestKit.expectTrue(
        containsDirection(rays, Vec3.normalize(Vec3.new(0, -1, -1), Vec3.zero)),
        "forward-down diagonal"
    )
end)

TestKit.test("identity orientation includes back, left, right and the other three down-diagonals", function()
    local rays = ProximityRays.directions(Quat.identity)
    TestKit.expectTrue(containsDirection(rays, Vec3.new(0, 0, 1)), "back")
    TestKit.expectTrue(containsDirection(rays, Vec3.new(-1, 0, 0)), "left")
    TestKit.expectTrue(containsDirection(rays, Vec3.new(1, 0, 0)), "right")
    TestKit.expectTrue(containsDirection(rays, Vec3.normalize(Vec3.new(0, -1, 1), Vec3.zero)), "back-down")
    TestKit.expectTrue(containsDirection(rays, Vec3.normalize(Vec3.new(-1, -1, 0), Vec3.zero)), "left-down")
    TestKit.expectTrue(containsDirection(rays, Vec3.normalize(Vec3.new(1, -1, 0), Vec3.zero)), "right-down")
end)

TestKit.test("the nine body rays rotate with the jet while the straight-down ray stays world down", function()
    local bankedRays = ProximityRays.directions(bankedNinetyDegrees)
    local identityRays = ProximityRays.directions(Quat.identity)
    for _, identityRay in identityRays do
        if not identityRay.isStraightDown then
            local rotated = Quat.rotate(bankedNinetyDegrees, identityRay.direction)
            TestKit.expectTrue(containsDirection(bankedRays, rotated), "body ray rotated by the bank")
        end
    end
    TestKit.expectTrue(containsDirection(bankedRays, Quat.up(bankedNinetyDegrees)), "banked body up")
end)
