--!strict
local TestKit = require("../TestKit")
local Engine = require("../../src/shared/FlightModel/Engine")
local PedalThrottle = require("../../src/shared/Control/PedalThrottle")

TestKit.test("no pedal held cruises at full military power", function()
    TestKit.expectEqual(PedalThrottle.setting(false, false), 0.9)
    TestKit.expectEqual(PedalThrottle.setting(false, false), Engine.AFTERBURNER_THRESHOLD)
end)

TestKit.test("accelerator held gives full afterburner", function()
    TestKit.expectEqual(PedalThrottle.setting(true, false), 1)
end)

TestKit.test("brake held cuts to idle", function()
    TestKit.expectEqual(PedalThrottle.setting(false, true), 0)
end)

TestKit.test("both held: the accelerator wins the throttle", function()
    TestKit.expectEqual(PedalThrottle.setting(true, true), 1)
end)
