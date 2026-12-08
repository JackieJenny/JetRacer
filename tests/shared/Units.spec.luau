--!strict
local TestKit = require("../TestKit")
local Units = require("../../src/shared/Units")

TestKit.test("one stud is one meter", function()
    TestKit.expectEqual(Units.STUDS_PER_METER, 1)
    TestKit.expectEqual(Units.metersToStuds(12.5), 12.5)
end)

TestKit.test("studs convert back to meters", function()
    TestKit.expectEqual(Units.studsToMeters(Units.metersToStuds(7.25)), 7.25)
end)

TestKit.test("meters per second convert to knots", function()
    TestKit.expectNear(Units.metersPerSecondToKnots(100), 194.38, 0.01)
end)

TestKit.test("meters per second convert to kilometers per hour", function()
    TestKit.expectNear(Units.metersPerSecondToKmh(100), 360, 1e-9)
end)
