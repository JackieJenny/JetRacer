--!strict
local TestKit = require("../TestKit")
local ValueNoise = require("../../src/shared/Course/ValueNoise")

local GRID_POINTS = 200
local GRID_SPACING = 0.37
local NEARBY_STEP = 0.01
local NEARBY_TOLERANCE = 0.05
local NEARBY_SAMPLES = 1000

TestKit.test("the same inputs give the same noise and a different seed gives different noise", function()
    TestKit.expectEqual(ValueNoise.sample(7, 12.5, 3.25), ValueNoise.sample(7, 12.5, 3.25))
    TestKit.expectTrue(
        ValueNoise.sample(7, 12.5, 3.25) ~= ValueNoise.sample(8, 12.5, 3.25),
        "seed changes noise"
    )
end)

TestKit.test("noise stays within -1 and 1 over a 200 by 200 grid", function()
    for column = 0, GRID_POINTS - 1 do
        for row = 0, GRID_POINTS - 1 do
            local value = ValueNoise.sample(11, column * GRID_SPACING, row * GRID_SPACING)
            TestKit.expectTrue(value >= -1 and value <= 1, string.format("noise %.6f is in range", value))
        end
    end
end)

TestKit.test("nearby points give nearby noise", function()
    for index = 1, NEARBY_SAMPLES do
        local x = index * 1.618
        local y = index * 0.731
        local difference = math.abs(ValueNoise.sample(3, x, y) - ValueNoise.sample(3, x + NEARBY_STEP, y))
        TestKit.expectTrue(
            difference < NEARBY_TOLERANCE,
            string.format("step change %.6f is small", difference)
        )
    end
end)

TestKit.test("negative and very large coordinates give finite noise", function()
    TestKit.expectFinite(ValueNoise.sample(5, -5000.5, 3), "negative coordinate")
    TestKit.expectFinite(ValueNoise.sample(5, 123456.7, -0.2), "large coordinate")
end)
