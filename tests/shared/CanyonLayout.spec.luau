--!strict
local CanyonConfig = require("../../src/shared/Course/CanyonConfig")
local CanyonLayout = require("../../src/shared/Course/CanyonLayout")
local Physics = require("../../src/shared/Physics")
local TestKit = require("../TestKit")

local CONTINUITY_TOLERANCE = 1e-6
local SAMPLE_SPACING_METERS = 25
local SEPARATION_SAMPLING_TOLERANCE_METERS = 2
local DERIVATIVE_STEP_METERS = 5
local FLOOR_DERIVATIVE_TOLERANCE = 1e-3

local config = CanyonConfig.layout
local layout = CanyonLayout.generate(config)
local samples = CanyonLayout.sample(layout, SAMPLE_SPACING_METERS)

local function segmentEndPoint(segment: CanyonLayout.Segment): CanyonLayout.PathPoint
    return CanyonLayout.pointAt(layout, segment.startDistanceMeters + segment.lengthMeters)
end

TestKit.test("a 9 g bend at 220 m/s has a 552 m radius", function()
    TestKit.expectNear(CanyonLayout.bendRadiusMeters(220, 9), 551.7974543345068, 1e-9)
end)

TestKit.test("flying a bend at its design speed needs exactly its load factor", function()
    for _, loadFactor in { 2, 5, 7.5, 9 } do
        local speed = config.designSpeedMetersPerSecond
        local radius = CanyonLayout.bendRadiusMeters(speed, loadFactor)
        local lateralG = speed * speed / radius / Physics.STANDARD_GRAVITY_METERS_PER_SECOND_SQUARED
        TestKit.expectNear(math.sqrt(lateralG * lateralG + 1), loadFactor, 1e-9)
    end
end)

TestKit.test("the same seed gives the same course and a different seed a different one", function()
    local again = CanyonLayout.generate(config)
    TestKit.expectEqual(#again.segments, #layout.segments)
    for index, segment in layout.segments do
        local other = again.segments[index]
        TestKit.expectEqual(other.startX, segment.startX)
        TestKit.expectEqual(other.startZ, segment.startZ)
        TestKit.expectEqual(other.curvaturePerMeter, segment.curvaturePerMeter)
        TestKit.expectEqual(other.lengthMeters, segment.lengthMeters)
        TestKit.expectEqual(other.endFloorMeters, segment.endFloorMeters)
    end
    local reseeded = table.clone(config)
    reseeded.seed = config.seed + 1
    local different = CanyonLayout.generate(reseeded)
    TestKit.expectTrue(
        different.segments[2].startX ~= layout.segments[2].startX,
        "different seed, different course"
    )
end)

TestKit.test("each segment starts where the previous one ended, with no kink or floor step", function()
    for index = 2, #layout.segments do
        local previousEnd = segmentEndPoint(layout.segments[index - 1])
        local segment = layout.segments[index]
        TestKit.expectNear(segment.startX, previousEnd.x, CONTINUITY_TOLERANCE)
        TestKit.expectNear(segment.startZ, previousEnd.z, CONTINUITY_TOLERANCE)
        TestKit.expectNear(segment.startHeadingRadians, previousEnd.headingRadians, CONTINUITY_TOLERANCE)
        TestKit.expectNear(segment.startFloorMeters, previousEnd.floorMeters, CONTINUITY_TOLERANCE)
        TestKit.expectNear(segment.startDistanceMeters, previousEnd.distanceMeters, CONTINUITY_TOLERANCE)
    end
end)

TestKit.test("every bend's radius matches its load factor, which stays in the configured range", function()
    local bendCount = 0
    for _, segment in layout.segments do
        local loadFactor = segment.loadFactor
        if loadFactor then
            bendCount += 1
            TestKit.expectTrue(loadFactor >= config.minBendLoadFactor, "load factor at or above minimum")
            TestKit.expectTrue(loadFactor <= config.maxBendLoadFactor, "load factor at or below maximum")
            local radius = CanyonLayout.bendRadiusMeters(config.designSpeedMetersPerSecond, loadFactor)
            TestKit.expectNear(math.abs(segment.curvaturePerMeter), 1 / radius, 1e-12)
        else
            TestKit.expectEqual(segment.curvaturePerMeter, 0)
        end
    end
    TestKit.expectTrue(bendCount > 0, "course has bends")
end)

TestKit.test("the course reaches its target length and stays inside the map bounds", function()
    TestKit.expectTrue(layout.lengthMeters >= config.targetLengthMeters, "long enough")
    for _, point in samples do
        TestKit.expectTrue(math.abs(point.x) <= config.boundsHalfExtentMeters, "x inside bounds")
        TestKit.expectTrue(math.abs(point.z) <= config.boundsHalfExtentMeters, "z inside bounds")
    end
end)

TestKit.test("distant parts of the course never come closer than the minimum separation", function()
    local window = CanyonLayout.exclusionWindowMeters(config)
    local required = config.minimumSeparationMeters - SEPARATION_SAMPLING_TOLERANCE_METERS
    for later = 1, #samples do
        for earlier = 1, later - 1 do
            local a, b = samples[later], samples[earlier]
            if a.distanceMeters - b.distanceMeters >= window then
                local gap = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
                TestKit.expectTrue(
                    gap >= required,
                    string.format("gap %.1f m at %.0f m", gap, a.distanceMeters)
                )
            end
        end
    end
end)

TestKit.test("the canyon floor stays in range and its slope and pull stay inside the limits", function()
    local gravity = Physics.STANDARD_GRAVITY_METERS_PER_SECOND_SQUARED
    local speedSquared = config.designSpeedMetersPerSecond ^ 2
    local step = DERIVATIVE_STEP_METERS
    for _, point in samples do
        TestKit.expectTrue(
            point.floorMeters >= config.minFloorMeters - CONTINUITY_TOLERANCE,
            "floor above minimum"
        )
        TestKit.expectTrue(
            point.floorMeters <= config.maxFloorMeters + CONTINUITY_TOLERANCE,
            "floor below maximum"
        )
        local distance = math.clamp(point.distanceMeters, step, layout.lengthMeters - step)
        local behind = CanyonLayout.pointAt(layout, distance - step).floorMeters
        local here = CanyonLayout.pointAt(layout, distance).floorMeters
        local ahead = CanyonLayout.pointAt(layout, distance + step).floorMeters
        local slope = math.abs(ahead - behind) / (2 * step)
        local pullG = math.abs(ahead - 2 * here + behind) / (step * step) * speedSquared / gravity
        TestKit.expectTrue(slope <= config.maxFloorGradient + FLOOR_DERIVATIVE_TOLERANCE, "floor gradient")
        TestKit.expectTrue(pullG <= config.maxFloorPullG + FLOOR_DERIVATIVE_TOLERANCE, "floor pull")
    end
end)
