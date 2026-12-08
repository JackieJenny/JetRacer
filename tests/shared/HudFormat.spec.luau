--!strict
local TestKit = require("../TestKit")
local AirframeDamage = require("../../src/shared/FlightModel/AirframeDamage")
local F16 = require("../../src/shared/Aircraft/F16")
local HudFormat = require("../../src/shared/HudFormat")

TestKit.test("speed is shown in whole kilometres per hour", function()
    TestKit.expectEqual(HudFormat.formatSpeedKmh(250), "900 km/h")
    TestKit.expectEqual(HudFormat.formatSpeedKmh(100.2), "361 km/h")
    TestKit.expectEqual(HudFormat.formatSpeedKmh(0), "0 km/h")
end)

TestKit.test("mach is shown to two decimal places", function()
    TestKit.expectEqual(HudFormat.formatMach(0.987), "M 0.99")
    TestKit.expectEqual(HudFormat.formatMach(1.2), "M 1.20")
end)

TestKit.test("load factor is shown to one decimal place with sign", function()
    TestKit.expectEqual(HudFormat.formatG(-2.96), "-3.0 G")
    TestKit.expectEqual(HudFormat.formatG(8.74), "8.7 G")
end)

TestKit.test("load factor that rounds to zero has no minus sign", function()
    TestKit.expectEqual(HudFormat.formatG(-0.04), "0.0 G")
end)

TestKit.test("angle of attack is shown in degrees to one decimal place", function()
    TestKit.expectEqual(HudFormat.formatAoa(math.rad(12.34)), "AOA 12.3°")
    TestKit.expectEqual(HudFormat.formatAoa(math.rad(-4)), "AOA -4.0°")
end)

TestKit.test("radar altitude is shown in whole metres or dashes without a ground return", function()
    TestKit.expectEqual(HudFormat.formatRadarAltitude(152.6), "RALT 153 m")
    TestKit.expectEqual(HudFormat.formatRadarAltitude(nil), "RALT ---")
end)

TestKit.test("health band is green above half health, orange down to a quarter, red below", function()
    TestKit.expectEqual(HudFormat.healthBand(0.4), "green")
    TestKit.expectEqual(HudFormat.healthBand(0.5), "orange")
    TestKit.expectEqual(HudFormat.healthBand(0.75), "orange")
    TestKit.expectEqual(HudFormat.healthBand(0.76), "red")
end)

TestKit.test("health is shown as the remaining percentage rounded down", function()
    TestKit.expectEqual(HudFormat.formatHealth(0.273), "HEALTH 72%")
    TestKit.expectEqual(HudFormat.formatHealth(0.004), "HEALTH 99%")
    TestKit.expectEqual(HudFormat.formatHealth(0), "HEALTH 100%")
end)

TestKit.test("whole health percentages are not lost to floating-point error", function()
    TestKit.expectEqual(HudFormat.formatHealth(0.9), "HEALTH 10%")
end)

TestKit.test("no proximity warning beyond 100 m or with nothing nearby", function()
    TestKit.expectEqual(HudFormat.proximityWarning(110, true, F16.airframe), nil)
    TestKit.expectEqual(HudFormat.proximityWarning(math.huge, true, F16.airframe), nil)
end)

TestKit.test("no proximity warning for a NaN distance", function()
    TestKit.expectEqual(HudFormat.proximityWarning(0 / 0, true, F16.airframe), nil)
end)

TestKit.test("low altitude warning at 100 m from the straight-down ray flashes at 3 Hz", function()
    local warning = HudFormat.proximityWarning(100, true, F16.airframe)
    assert(warning, "expected a warning at 100 m")
    TestKit.expectEqual(warning.text, "LOW ALTITUDE")
    TestKit.expectEqual(warning.flashHz, 3)
    TestKit.expectEqual(warning.critical, false)
end)

TestKit.test("terrain warning at 30 m from another ray flashes at the same 3 Hz", function()
    local warning = HudFormat.proximityWarning(30, false, F16.airframe)
    assert(warning, "expected a warning at 30 m")
    TestKit.expectEqual(warning.text, "TERRAIN")
    TestKit.expectEqual(warning.flashHz, 3)
    TestKit.expectEqual(warning.critical, false)
end)

TestKit.test("proximity warning is critical at 10 m", function()
    local warning = HudFormat.proximityWarning(10, true, F16.airframe)
    assert(warning, "expected a warning at 10 m")
    TestKit.expectEqual(warning.critical, true)
    TestKit.expectEqual(warning.flashHz, 3)
end)

TestKit.test("proximity warning flash rate stays at 3 Hz inside 10 m", function()
    local warning = HudFormat.proximityWarning(5, false, F16.airframe)
    assert(warning, "expected a warning at 5 m")
    TestKit.expectEqual(warning.flashHz, 3)
    TestKit.expectEqual(warning.critical, true)
end)

TestKit.test("airframe is protected when over-G near terrain", function()
    TestKit.expectEqual(HudFormat.airframeStatus(17, 1, 0.3, F16.airframe), "PROTECTED")
end)

TestKit.test("airframe is protected when beyond the negative onset near terrain", function()
    TestKit.expectEqual(HudFormat.airframeStatus(-6, 0.5, 0, F16.airframe), "PROTECTED")
end)

TestKit.test("damaged airframe near terrain without over-G is repairing", function()
    TestKit.expectEqual(HudFormat.airframeStatus(5, 0.5, 0.3, F16.airframe), "REPAIRING")
end)

TestKit.test("undamaged airframe near terrain without over-G has no status", function()
    TestKit.expectEqual(HudFormat.airframeStatus(5, 0.5, 0, F16.airframe), nil)
end)

TestKit.test("over-G away from terrain has no status", function()
    TestKit.expectEqual(HudFormat.airframeStatus(17, 0, 0.3, F16.airframe), nil)
end)

local function proximityFactorAt(distanceMeters: number): number
    return AirframeDamage.proximityFactor(distanceMeters, F16.airframe)
end

TestKit.test("20 g at 88.75 m is protected because it is inside the 100 m range", function()
    TestKit.expectEqual(proximityFactorAt(88.75), 0.125)
    TestKit.expectEqual(HudFormat.airframeStatus(20, proximityFactorAt(88.75), 0, F16.airframe), "PROTECTED")
    TestKit.expectEqual(
        HudFormat.airframeStatus(20, proximityFactorAt(88.75), 0.3, F16.airframe),
        "PROTECTED"
    )
end)

TestKit.test("20 g at 100 m and beyond is losing health, so it is not protected", function()
    TestKit.expectEqual(HudFormat.airframeStatus(20, proximityFactorAt(100), 0, F16.airframe), nil)
    TestKit.expectEqual(HudFormat.airframeStatus(20, proximityFactorAt(130), 0.3, F16.airframe), nil)
end)

TestKit.test("17 g at 10 m is protected", function()
    TestKit.expectEqual(HudFormat.airframeStatus(17, proximityFactorAt(10), 0, F16.airframe), "PROTECTED")
end)

TestKit.test("17 g at 55 m takes no damage, so it is protected", function()
    TestKit.expectEqual(HudFormat.airframeStatus(17, proximityFactorAt(55), 0, F16.airframe), "PROTECTED")
    TestKit.expectEqual(HudFormat.airframeStatus(17, proximityFactorAt(55), 0.3, F16.airframe), "PROTECTED")
end)

TestKit.test("16 g at 55 m is protected while a damaged airframe repairs", function()
    TestKit.expectEqual(HudFormat.airframeStatus(16, proximityFactorAt(55), 0.3, F16.airframe), "PROTECTED")
end)

local FLASH_TEST_FRAME_SECONDS = 1 / 60
local FLASH_TEST_FRAME_COUNT = 60

local function countFlashToggles(startingPhase: number, flashHzAtFrame: (number) -> number): number
    local phase = startingPhase
    local wasVisible = phase % 1 < 0.5
    local toggles = 0
    for frame = 1, FLASH_TEST_FRAME_COUNT do
        local visible
        phase, visible = HudFormat.advanceFlashPhase(phase, flashHzAtFrame(frame), FLASH_TEST_FRAME_SECONDS)
        if visible ~= wasVisible then
            toggles += 1
        end
        wasVisible = visible
    end
    return toggles
end

TestKit.test("flash at a constant 4 Hz toggles 8 times in one second", function()
    TestKit.expectEqual(
        countFlashToggles(0.1, function()
            return 4
        end),
        8
    )
end)

TestKit.test("flash ramping from 2 to 8 Hz toggles steadily from any starting phase", function()
    local function rampingHz(frame: number): number
        return 2 + 6 * frame / FLASH_TEST_FRAME_COUNT
    end
    for startingPhaseTenths = 0, 9 do
        local toggles = countFlashToggles(startingPhaseTenths / 10, rampingHz)
        TestKit.expectTrue(toggles >= 9 and toggles <= 11, string.format("toggles %d in 9..11", toggles))
    end
end)

TestKit.test("flash phase stays within one cycle and is visible in the first half", function()
    local phase, visible = HudFormat.advanceFlashPhase(0, 8, 10.01)
    TestKit.expectTrue(phase >= 0 and phase < 1, "phase wrapped into [0, 1)")
    TestKit.expectEqual(visible, phase < 0.5)
end)

TestKit.test("boosting near terrain is protected, even at 1 g", function()
    TestKit.expectEqual(
        HudFormat.airframeStatus(1, proximityFactorAt(55), 0, F16.airframe, true),
        "PROTECTED"
    )
    TestKit.expectEqual(
        HudFormat.airframeStatus(1, proximityFactorAt(10), 0.3, F16.airframe, true),
        "PROTECTED"
    )
end)

TestKit.test("boosting beyond 100 m is losing health, so it is not protected", function()
    TestKit.expectEqual(HudFormat.airframeStatus(1, proximityFactorAt(100), 0, F16.airframe, true), nil)
    TestKit.expectEqual(HudFormat.airframeStatus(1, proximityFactorAt(130), 0.3, F16.airframe, true), nil)
end)

TestKit.test("not boosting at 1 g near terrain still has no protected tag", function()
    TestKit.expectEqual(HudFormat.airframeStatus(1, proximityFactorAt(55), 0, F16.airframe, false), nil)
    TestKit.expectEqual(HudFormat.airframeStatus(1, proximityFactorAt(55), 0, F16.airframe), nil)
end)
