--!strict
local TestKit = require("../TestKit")
local Lookup = require("../../src/shared/Math/Lookup")
local F16 = require("../../src/shared/Aircraft/F16")

local function liftAt(alphaDegrees: number, mach: number): number
    return Lookup.sample2D(F16.liftCoefficient, math.rad(alphaDegrees), mach)
end

TestKit.test("lift is finite far outside the table", function()
    TestKit.expectFinite(liftAt(90, 2.5), "alpha 90 deg, Mach 2.5")
    TestKit.expectFinite(liftAt(120, -1), "alpha 120 deg, Mach -1")
    TestKit.expectFinite(liftAt(-60, 0), "alpha -60 deg, Mach 0")
end)

TestKit.test("lift peaks between 30 and 40 deg at Mach 0.4 and breaks by 50 deg", function()
    local peakAlphaDegrees = -20
    local peakLift = liftAt(-20, 0.4)
    for alphaDegrees = -20, 90 do
        local lift = liftAt(alphaDegrees, 0.4)
        if lift > peakLift then
            peakLift = lift
            peakAlphaDegrees = alphaDegrees
        end
    end
    TestKit.expectTrue(peakAlphaDegrees >= 30 and peakAlphaDegrees <= 40, "peak alpha within 30..40 deg")
    TestKit.expectTrue(liftAt(50, 0.4) < peakLift, "lift at 50 deg below the peak")
end)

TestKit.test("lift table spans alpha -180..180 deg and the required Mach breakpoints", function()
    local alphaBreakpoints = F16.liftCoefficient.xs
    TestKit.expectNear(alphaBreakpoints[1], math.rad(-180), 1e-12)
    TestKit.expectNear(alphaBreakpoints[#alphaBreakpoints], math.rad(180), 1e-12)
    local expectedMachBreakpoints = { 0, 0.6, 0.9, 1.2, 2.0 }
    TestKit.expectEqual(#F16.liftCoefficient.ys, #expectedMachBreakpoints)
    for index, mach in expectedMachBreakpoints do
        TestKit.expectEqual(F16.liftCoefficient.ys[index], mach)
    end
end)

TestKit.test("zero-lift drag rises past 1.8x through the transonic drag rise", function()
    local subsonic = Lookup.sample1D(F16.zeroLiftDrag, 0.8)
    local transonic = Lookup.sample1D(F16.zeroLiftDrag, 1.05)
    TestKit.expectTrue(transonic > 1.8 * subsonic, "CD0(1.05) > 1.8 * CD0(0.8)")
end)

TestKit.test("lift is continuous and near zero across alpha +-180 deg at every Mach", function()
    for _, mach in { 0, 0.6, 0.9, 1.2, 2.0 } do
        local nearPositive = liftAt(179.9, mach)
        local nearNegative = liftAt(-179.9, mach)
        TestKit.expectNear(nearPositive, 0, 0.02)
        TestKit.expectNear(nearNegative, 0, 0.02)
        TestKit.expectNear(nearPositive, nearNegative, 0.02)
    end
end)

TestKit.test("lift is near zero with the flow straight onto the top surface", function()
    for _, mach in { 0, 0.6, 0.9, 1.2, 2.0 } do
        TestKit.expectNear(liftAt(-90, mach), 0, 1e-9)
    end
end)

TestKit.test("measured lift rows from -20 to 90 deg are unchanged", function()
    TestKit.expectEqual(liftAt(-20, 0), -0.90)
    TestKit.expectEqual(liftAt(-20, 2.0), -0.55)
    TestKit.expectEqual(liftAt(35, 0), 1.65)
    TestKit.expectEqual(liftAt(80, 1.2), 0.28)
    TestKit.expectEqual(liftAt(90, 0.9), 0.00)
end)

TestKit.test("static military thrust is 79 kN", function()
    TestKit.expectEqual(Lookup.sample1D(F16.militaryThrustN, 0), 79000)
end)

TestKit.test("static afterburner thrust is 129 kN", function()
    TestKit.expectEqual(Lookup.sample1D(F16.afterburnerThrustN, 0), 129000)
end)

TestKit.test("fly-by-wire limits match the constraints", function()
    TestKit.expectEqual(F16.fbw.maxPositiveG, 12)
    TestKit.expectEqual(F16.fbw.maxNegativeG, -4)
    TestKit.expectEqual(F16.fbw.maxAoaRad, math.rad(28))
    TestKit.expectEqual(F16.fbw.maxRollRateRadPerSec, 5.5)
    TestKit.expectEqual(F16.airbrakeFbw.maxPositiveG, 20)
    TestKit.expectEqual(F16.airbrakeFbw.maxAoaRad, math.rad(35))
end)

TestKit.test("airbrake limits raise G and AoA above normal and past the damage onset", function()
    TestKit.expectTrue(
        F16.airbrakeFbw.maxPositiveG > F16.airframe.positiveDamageOnsetG,
        "airbrake G cap past onset"
    )
    TestKit.expectTrue(F16.airbrakeFbw.maxAoaRad > F16.fbw.maxAoaRad, "airbrake AoA cap above normal")
    TestKit.expectEqual(F16.airbrakeFbw.maxNegativeG, F16.fbw.maxNegativeG)
    TestKit.expectEqual(F16.airbrakeFbw.maxRollRateRadPerSec, F16.fbw.maxRollRateRadPerSec)
end)

TestKit.test("lift scale is game-tuned between 1.3 and 1.5", function()
    TestKit.expectTrue(F16.liftScale >= 1.3 and F16.liftScale <= 1.5, "lift scale in range")
end)

TestKit.test("mass properties match the Stevens and Lewis starting data", function()
    TestKit.expectEqual(F16.massKg, 9295)
    TestKit.expectEqual(F16.wingAreaM2, 27.87)
    TestKit.expectEqual(F16.wingSpanM, 9.144)
    TestKit.expectEqual(F16.meanChordM, 3.45)
    TestKit.expectEqual(F16.inertia.xx, 12875)
    TestKit.expectEqual(F16.inertia.yy, 75674)
    TestKit.expectEqual(F16.inertia.zz, 85552)
    TestKit.expectEqual(F16.inertia.xz, 1331)
end)

TestKit.test("stability and damping derivatives have stabilising signs", function()
    TestKit.expectTrue(F16.pitchStability < 0, "Cm alpha negative")
    TestKit.expectTrue(F16.yawStability > 0, "Cn beta positive")
    TestKit.expectTrue(F16.sideForcePerBeta < 0, "CY beta negative")
    TestKit.expectTrue(F16.rollDamping < 0, "roll damping negative")
    TestKit.expectTrue(F16.pitchDamping < 0, "pitch damping negative")
    TestKit.expectTrue(F16.yawDamping < 0, "yaw damping negative")
end)

TestKit.test("identity and versioning fields", function()
    TestKit.expectEqual(F16.id, "F16")
    TestKit.expectEqual(F16.flightModelVersion, 2)
end)

TestKit.test("collision box encloses the visible jet model", function()
    local box = F16.collisionBox
    TestKit.expectEqual(box.sizeM.x, F16.wingSpanM)
    TestKit.expectNear(box.sizeM.y, 4.5, 1e-12)
    TestKit.expectEqual(box.sizeM.z, 15)
    TestKit.expectEqual(box.centerOffsetM.x, 0)
    TestKit.expectNear(box.centerOffsetM.y, 1.45, 1e-12)
    TestKit.expectEqual(box.centerOffsetM.z, 0)
end)

TestKit.test("airframe proximity band and rates are sane", function()
    local airframe = F16.airframe
    TestKit.expectTrue(airframe.fullProximityMeters >= 0, "full proximity distance is not negative")
    TestKit.expectTrue(
        airframe.fullProximityMeters < airframe.proximityRangeMeters,
        "full proximity distance is inside the proximity range"
    )
    TestKit.expectTrue(airframe.damagePerGPerSecond > 0, "damage rate is positive")
    TestKit.expectTrue(airframe.healPerSecond > 0, "heal rate is positive")
end)

TestKit.test("boost is stronger than the afterburner and costs airframe health", function()
    TestKit.expectTrue(F16.boostThrustMultiplier > 1, "boost thrust multiplier is above 1")
    TestKit.expectTrue(F16.airframe.boostDamagePerSecond > 0, "boost damage rate is positive")
end)
