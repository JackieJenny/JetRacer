--!strict
local TestKit = require("../TestKit")
local CriticalDamping = require("../../src/shared/Control/CriticalDamping")
local Vec3 = require("../../src/shared/Math/Vec3")

local OMEGA_RAD_PER_SEC = 8
local UNIT_TARGET = Vec3.new(1, 0, 0)
local NINETY_FIVE_PERCENT_OMEGA_TIMES_SECONDS = 4.7439

local function stepResponse(dt: number, durationSeconds: number): { number }
    local position = Vec3.zero
    local velocity = Vec3.zero
    local samples = {}
    for _ = 1, math.round(durationSeconds / dt) do
        position, velocity = CriticalDamping.step(position, velocity, UNIT_TARGET, OMEGA_RAD_PER_SEC, dt)
        table.insert(samples, position.x)
    end
    return samples
end

TestKit.test("unit step response never overshoots the target", function()
    for _, dt in { 1 / 60, 1 / 240 } do
        local previous = 0
        for _, x in stepResponse(dt, 5) do
            TestKit.expectTrue(x <= 1 + 1e-9, "no overshoot")
            TestKit.expectTrue(x >= previous - 1e-12, "monotonic approach")
            previous = x
        end
    end
end)

TestKit.test("unit step reaches 95 percent at the critically damped time for omega 8", function()
    local dt = 1 / 240
    local samples = stepResponse(dt, 2)
    local expectedSeconds = NINETY_FIVE_PERCENT_OMEGA_TIMES_SECONDS / OMEGA_RAD_PER_SEC
    local firstAbove = 0
    for index, x in samples do
        if x >= 0.95 then
            firstAbove = index
            break
        end
    end
    TestKit.expectNear(firstAbove * dt, expectedSeconds, dt)
end)

TestKit.test("step matches the closed form so it is frame rate independent", function()
    local at60 = stepResponse(1 / 60, 0.5)
    local at240 = stepResponse(1 / 240, 0.5)
    local omegaT = OMEGA_RAD_PER_SEC * 0.5
    local exact = 1 - (1 + omegaT) * math.exp(-omegaT)
    TestKit.expectNear(at60[#at60], exact, 1e-12)
    TestKit.expectNear(at240[#at240], exact, 1e-12)
end)

TestKit.test("one large step stays stable and between start and target", function()
    local position, velocity =
        CriticalDamping.step(Vec3.zero, Vec3.new(0, 0, 0), UNIT_TARGET, OMEGA_RAD_PER_SEC, 0.25)
    TestKit.expectTrue(position.x > 0 and position.x <= 1, "position within the step")
    TestKit.expectFinite(velocity.x, "velocity")
    TestKit.expectTrue(velocity.x >= 0, "still approaching")
    local fast, fastVelocity =
        CriticalDamping.step(Vec3.zero, Vec3.new(-50, 20, 0), UNIT_TARGET, OMEGA_RAD_PER_SEC, 0.25)
    TestKit.expectTrue(Vec3.length(Vec3.sub(fast, UNIT_TARGET)) < 10, "moving start does not blow up")
    TestKit.expectFinite(fastVelocity.x, "fast velocity")
end)

TestKit.test("zero time step leaves the state unchanged", function()
    local position, velocity =
        CriticalDamping.step(Vec3.new(2, 3, 4), Vec3.new(1, 1, 1), UNIT_TARGET, OMEGA_RAD_PER_SEC, 0)
    TestKit.expectNear(Vec3.length(Vec3.sub(position, Vec3.new(2, 3, 4))), 0, 1e-12)
    TestKit.expectNear(Vec3.length(Vec3.sub(velocity, Vec3.new(1, 1, 1))), 0, 1e-12)
end)
