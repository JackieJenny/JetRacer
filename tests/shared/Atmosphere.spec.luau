--!strict
local TestKit = require("../TestKit")
local Atmosphere = require("../../src/shared/Atmosphere")

TestKit.test("sea level density is ISA", function()
    TestKit.expectNear(Atmosphere.densityAt(0), 1.225, 1e-3)
end)

TestKit.test("density at 1000 m is ISA", function()
    TestKit.expectNear(Atmosphere.densityAt(1000), 1.112, 2e-3)
end)

TestKit.test("sea level speed of sound is ISA", function()
    TestKit.expectNear(Atmosphere.speedOfSoundAt(0), 340.29, 0.05)
end)

TestKit.test("altitude below the floor clamps to the floor", function()
    TestKit.expectEqual(Atmosphere.densityAt(-10000), Atmosphere.densityAt(-500))
end)

TestKit.test("altitude above the ceiling clamps to the ceiling", function()
    TestKit.expectEqual(Atmosphere.densityAt(30000), Atmosphere.densityAt(11000))
    TestKit.expectEqual(Atmosphere.speedOfSoundAt(30000), Atmosphere.speedOfSoundAt(11000))
end)

TestKit.test("density and speed of sound fall with altitude", function()
    TestKit.expectTrue(
        Atmosphere.densityAt(5000) < Atmosphere.densityAt(1000),
        "density at 5000 m below 1000 m"
    )
    TestKit.expectTrue(
        Atmosphere.speedOfSoundAt(5000) < Atmosphere.speedOfSoundAt(1000),
        "speed of sound at 5000 m below 1000 m"
    )
end)
