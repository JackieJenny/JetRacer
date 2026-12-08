--!strict
local TestKit = require("../TestKit")
local Lookup = require("../../src/shared/Math/Lookup")

local line = Lookup.table1D({ 0, 10, 20 }, { 0, 100, 50 })

local grid = Lookup.table2D({ 0, 1 }, { 0, 10 }, {
    { 0, 10 },
    { 20, 40 },
})

TestKit.test("sample1D interpolates at a midpoint", function()
    TestKit.expectNear(Lookup.sample1D(line, 5), 50, 1e-12)
    TestKit.expectNear(Lookup.sample1D(line, 15), 75, 1e-12)
end)

TestKit.test("sample1D returns breakpoint values exactly", function()
    TestKit.expectEqual(Lookup.sample1D(line, 10), 100)
    TestKit.expectEqual(Lookup.sample1D(line, 20), 50)
end)

TestKit.test("sample1D below the first x returns the first value", function()
    TestKit.expectEqual(Lookup.sample1D(line, -5), 0)
end)

TestKit.test("sample1D above the last x returns the last value", function()
    TestKit.expectEqual(Lookup.sample1D(line, 1000), 50)
end)

TestKit.test("sample2D interpolates bilinearly inside the grid", function()
    TestKit.expectNear(Lookup.sample2D(grid, 0.5, 5), 17.5, 1e-12)
    TestKit.expectNear(Lookup.sample2D(grid, 1, 5), 30, 1e-12)
    TestKit.expectNear(Lookup.sample2D(grid, 0.5, 0), 10, 1e-12)
end)

TestKit.test("sample2D clamps outside the grid to the edge values", function()
    TestKit.expectEqual(Lookup.sample2D(grid, -3, -3), 0)
    TestKit.expectEqual(Lookup.sample2D(grid, 9, 99), 40)
    TestKit.expectNear(Lookup.sample2D(grid, 0.5, 99), 25, 1e-12)
end)

TestKit.test("table1D rejects mismatched lengths", function()
    local succeeded = pcall(Lookup.table1D, { 0, 1 }, { 0 })
    TestKit.expectEqual(succeeded, false)
end)

TestKit.test("table1D rejects breakpoints that do not increase", function()
    local succeeded = pcall(Lookup.table1D, { 0, 2, 1 }, { 0, 1, 2 })
    TestKit.expectEqual(succeeded, false)
end)

TestKit.test("table2D rejects a row of the wrong length", function()
    local succeeded = pcall(Lookup.table2D, { 0, 1 }, { 0, 1 }, { { 0, 1 }, { 0 } })
    TestKit.expectEqual(succeeded, false)
end)
