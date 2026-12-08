--!strict
local TestKit = require("../TestKit")

TestKit.test("expectNear accepts values within tolerance", function()
    TestKit.expectNear(1.0, 1.05, 0.1)
end)

TestKit.test("expectNear rejects values outside tolerance", function()
    local succeeded = pcall(TestKit.expectNear, 1.0, 1.2, 0.1)
    TestKit.expectTrue(not succeeded, "expectNear raised an error")
end)

TestKit.test("expectNear rejects NaN actual", function()
    local succeeded = pcall(TestKit.expectNear, 0 / 0, 0, 1)
    TestKit.expectTrue(not succeeded, "expectNear raised an error for NaN")
end)

TestKit.test("expectFinite rejects NaN", function()
    local succeeded = pcall(TestKit.expectFinite, 0 / 0, "nan")
    TestKit.expectTrue(not succeeded, "expectFinite raised an error for NaN")
end)

TestKit.test("expectFinite rejects positive infinity", function()
    local succeeded = pcall(TestKit.expectFinite, math.huge, "positive infinity")
    TestKit.expectTrue(not succeeded, "expectFinite raised an error for math.huge")
end)

TestKit.test("expectFinite rejects negative infinity", function()
    local succeeded = pcall(TestKit.expectFinite, -math.huge, "negative infinity")
    TestKit.expectTrue(not succeeded, "expectFinite raised an error for -math.huge")
end)

TestKit.test("expectFinite accepts a normal number", function()
    TestKit.expectFinite(3.5, "normal number")
end)
