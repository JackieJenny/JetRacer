--!strict
local TestKit = require("../TestKit")
local Vec3 = require("../../src/shared/Math/Vec3")
local Quat = require("../../src/shared/Math/Quat")
local Atmosphere = require("../../src/shared/Atmosphere")
local Lookup = require("../../src/shared/Math/Lookup")
local Types = require("../../src/shared/Types")
local F16 = require("../../src/shared/Aircraft/F16")
local Aerodynamics = require("../../src/shared/FlightModel/Aerodynamics")
local Physics = require("../../src/shared/Physics")

local SEA_LEVEL_METERS = 0
local TRIM_CHECK_ALTITUDE_METERS = 10000
local GRAVITY_METERS_PER_SECOND_SQUARED = Physics.STANDARD_GRAVITY_METERS_PER_SECOND_SQUARED
local PITCH_AXIS = Vec3.new(1, 0, 0)
local BODY_UP = Vec3.new(0, 1, 0)

local function stateWith(
    altitudeMeters: number,
    orientation: Quat.Quat,
    velocity: Vec3.Vec3,
    bodyRate: Vec3.Vec3,
    surfaces: Types.ControlAxes
): Types.FlightState
    return {
        position = Vec3.new(0, altitudeMeters, 0),
        orientation = orientation,
        velocity = velocity,
        bodyRate = bodyRate,
        surfaces = surfaces,
        engineSpool = 0,
        airframe = { damage = 0, destroyed = false },
        simTime = 0,
    }
end

local function neutralSurfaces(): Types.ControlAxes
    return { pitch = 0, roll = 0, yaw = 0 }
end

local function levelStateAt(altitudeMeters: number, speed: number, aoaRad: number): Types.FlightState
    return stateWith(
        altitudeMeters,
        Quat.fromAxisAngle(PITCH_AXIS, aoaRad),
        Vec3.new(0, 0, -speed),
        Vec3.zero,
        neutralSurfaces()
    )
end

local function levelState(speed: number, aoaRad: number): Types.FlightState
    return levelStateAt(SEA_LEVEL_METERS, speed, aoaRad)
end

local function bodyVelocityState(bodyVelocity: Vec3.Vec3): Types.FlightState
    return stateWith(SEA_LEVEL_METERS, Quat.identity, bodyVelocity, Vec3.zero, neutralSurfaces())
end

local function liftOf(state: Types.FlightState): number
    local result = Aerodynamics.compute(state, F16)
    local bodyVelocity = Quat.inverseRotate(state.orientation, state.velocity)
    local windDirection = Vec3.normalize(bodyVelocity, Vec3.zero)
    local perpendicularForce =
        Vec3.sub(result.forceBody, Vec3.scale(windDirection, Vec3.dot(result.forceBody, windDirection)))
    local liftMagnitude = Vec3.length(perpendicularForce)
    return if Vec3.dot(perpendicularForce, BODY_UP) >= 0 then liftMagnitude else -liftMagnitude
end

local function dragOf(state: Types.FlightState): number
    local result = Aerodynamics.compute(state, F16)
    local bodyVelocity = Quat.inverseRotate(state.orientation, state.velocity)
    local windDirection = Vec3.normalize(bodyVelocity, Vec3.zero)
    return -Vec3.dot(result.forceBody, windDirection)
end

local function expectResultFinite(result: Aerodynamics.AeroResult, label: string)
    TestKit.expectFinite(result.forceBody.x, label .. " forceBody.x")
    TestKit.expectFinite(result.forceBody.y, label .. " forceBody.y")
    TestKit.expectFinite(result.forceBody.z, label .. " forceBody.z")
    TestKit.expectFinite(result.momentBody.x, label .. " momentBody.x")
    TestKit.expectFinite(result.momentBody.y, label .. " momentBody.y")
    TestKit.expectFinite(result.momentBody.z, label .. " momentBody.z")
    TestKit.expectFinite(result.aoaRad, label .. " aoaRad")
    TestKit.expectFinite(result.betaRad, label .. " betaRad")
    TestKit.expectFinite(result.mach, label .. " mach")
    TestKit.expectFinite(result.dynamicPressure, label .. " dynamicPressure")
    TestKit.expectFinite(result.airspeed, label .. " airspeed")
end

TestKit.test("aoa_matches_pitch", function()
    local result = Aerodynamics.compute(levelState(200, math.rad(5)), F16)
    TestKit.expectNear(result.aoaRad, math.rad(5), 1e-9)
    TestKit.expectNear(result.betaRad, 0, 1e-12)
    TestKit.expectNear(result.airspeed, 200, 1e-9)
end)

TestKit.test("aoa is negative when the nose is below the velocity vector", function()
    local result = Aerodynamics.compute(levelState(200, math.rad(-4)), F16)
    TestKit.expectNear(result.aoaRad, math.rad(-4), 1e-9)
end)

TestKit.test("mach and dynamic pressure follow the atmosphere", function()
    local altitudeMeters = 3000
    local result = Aerodynamics.compute(levelStateAt(altitudeMeters, 250, 0), F16)
    TestKit.expectNear(result.mach, 250 / Atmosphere.speedOfSoundAt(altitudeMeters), 1e-12)
    TestKit.expectNear(result.dynamicPressure, 0.5 * Atmosphere.densityAt(altitudeMeters) * 250 * 250, 1e-6)
end)

TestKit.test("lift_supports_weight_near_trim", function()
    local weightN = F16.massKg * GRAVITY_METERS_PER_SECOND_SQUARED
    local lift = liftOf(levelStateAt(TRIM_CHECK_ALTITUDE_METERS, 200, math.rad(5)))
    TestKit.expectTrue(lift > 0.6 * weightN, "lift above 0.6 x weight")
    TestKit.expectTrue(lift < 2.5 * weightN, "lift below 2.5 x weight")
end)

TestKit.test("lift is perpendicular to the velocity and points toward body up", function()
    local state = levelState(200, math.rad(5))
    local result = Aerodynamics.compute(state, F16)
    local dynamicPressureTimesArea = result.dynamicPressure * F16.wingAreaM2
    local expectedLiftCoefficient = Lookup.sample2D(F16.liftCoefficient, math.rad(5), result.mach)
        * F16.liftScale
    TestKit.expectNear(liftOf(state), dynamicPressureTimesArea * expectedLiftCoefficient, 1e-6)
    TestKit.expectNear(result.forceBody.x, 0, 1e-9)
end)

TestKit.test("stall_reduces_lift", function()
    local liftAt35 = liftOf(levelState(80, math.rad(35)))
    local liftAt45 = liftOf(levelState(80, math.rad(45)))
    TestKit.expectTrue(liftAt45 < liftAt35, "lift at 45 deg below lift at 35 deg")
end)

TestKit.test("drag opposes the velocity", function()
    TestKit.expectTrue(dragOf(levelState(200, math.rad(5))) > 0, "drag positive along the relative wind")
end)

TestKit.test("transonic_drag_rise", function()
    local speedOfSound = Atmosphere.speedOfSoundAt(SEA_LEVEL_METERS)
    local function dragCoefficientAt(mach: number): number
        local state = levelState(mach * speedOfSound, 0)
        local result = Aerodynamics.compute(state, F16)
        return dragOf(state) / (result.dynamicPressure * F16.wingAreaM2)
    end
    TestKit.expectTrue(dragCoefficientAt(1.05) > 1.8 * dragCoefficientAt(0.8), "CD(1.05) > 1.8 x CD(0.8)")
end)

TestKit.test("high alpha drag exceeds drag at 20 deg for the same airspeed", function()
    local dragAt20 = dragOf(levelState(80, math.rad(20)))
    local dragAt60 = dragOf(levelState(80, math.rad(60)))
    TestKit.expectTrue(dragAt60 > dragAt20, "drag at 60 deg above drag at 20 deg")
end)

TestKit.test("high alpha drag coefficient is 1.2 on the F-16", function()
    TestKit.expectEqual(F16.highAlphaDragCoefficient, 1.2)
end)

TestKit.test("pitch_damping_opposes_rate", function()
    local still = levelState(200, 0)
    local pitching = levelState(200, 0)
    pitching.bodyRate = Vec3.new(1, 0, 0)
    local stillMoment = Aerodynamics.compute(still, F16).momentBody.x
    local pitchingMoment = Aerodynamics.compute(pitching, F16).momentBody.x
    TestKit.expectTrue(
        pitchingMoment - stillMoment < 0,
        "pitch rate +1 gives a negative pitch moment increment"
    )
end)

TestKit.test("roll damping opposes a right roll rate", function()
    local still = levelState(200, 0)
    local rolling = levelState(200, 0)
    rolling.bodyRate = Vec3.new(0, 0, -1)
    local increment = Aerodynamics.compute(rolling, F16).momentBody.z
        - Aerodynamics.compute(still, F16).momentBody.z
    TestKit.expectTrue(increment > 0, "moment about +Z opposes a rate about -Z")
end)

TestKit.test("yaw damping opposes a nose-right yaw rate", function()
    local still = levelState(200, 0)
    local yawing = levelState(200, 0)
    yawing.bodyRate = Vec3.new(0, -1, 0)
    local increment = Aerodynamics.compute(yawing, F16).momentBody.y
        - Aerodynamics.compute(still, F16).momentBody.y
    TestKit.expectTrue(increment > 0, "moment about +Y opposes a rate about -Y")
end)

TestKit.test("positive pitch deflection rotates the nose toward body up", function()
    local neutral = levelState(200, 0)
    local deflected = levelState(200, 0)
    deflected.surfaces = { pitch = math.rad(10), roll = 0, yaw = 0 }
    local increment = Vec3.sub(
        Aerodynamics.compute(deflected, F16).momentBody,
        Aerodynamics.compute(neutral, F16).momentBody
    )
    local noseMotion = Vec3.cross(increment, Vec3.new(0, 0, -1))
    TestKit.expectTrue(noseMotion.y > 0, "nose moves toward +Y")
    TestKit.expectNear(noseMotion.x, 0, 1e-9)
end)

TestKit.test("positive roll deflection lowers the right wing", function()
    local neutral = levelState(200, 0)
    local deflected = levelState(200, 0)
    deflected.surfaces = { pitch = 0, roll = math.rad(10), yaw = 0 }
    local increment = Vec3.sub(
        Aerodynamics.compute(deflected, F16).momentBody,
        Aerodynamics.compute(neutral, F16).momentBody
    )
    local rightWingMotion = Vec3.cross(increment, Vec3.new(1, 0, 0))
    TestKit.expectTrue(rightWingMotion.y < 0, "right wing moves toward -Y")
    TestKit.expectNear(increment.x, 0, 1e-9)
    TestKit.expectNear(increment.y, 0, 1e-9)
end)

TestKit.test("positive yaw deflection swings the nose toward body right", function()
    local neutral = levelState(200, 0)
    local deflected = levelState(200, 0)
    deflected.surfaces = { pitch = 0, roll = 0, yaw = math.rad(10) }
    local increment = Vec3.sub(
        Aerodynamics.compute(deflected, F16).momentBody,
        Aerodynamics.compute(neutral, F16).momentBody
    )
    local noseMotion = Vec3.cross(increment, Vec3.new(0, 0, -1))
    TestKit.expectTrue(noseMotion.x > 0, "nose moves toward +X")
    TestKit.expectNear(increment.x, 0, 1e-9)
    TestKit.expectNear(increment.z, 0, 1e-9)
end)

TestKit.test("positive alpha gives a nose-down restoring pitch moment", function()
    local result = Aerodynamics.compute(levelState(200, math.rad(10)), F16)
    TestKit.expectTrue(result.momentBody.x < 0, "pitch moment about +X negative")
end)

TestKit.test("beta is positive with wind from the right", function()
    local result = Aerodynamics.compute(bodyVelocityState(Vec3.new(20, 0, -200)), F16)
    TestKit.expectNear(result.betaRad, math.asin(20 / math.sqrt(20 * 20 + 200 * 200)), 1e-12)
end)

TestKit.test("side force from positive beta opposes the sideslip toward body left", function()
    local result = Aerodynamics.compute(bodyVelocityState(Vec3.new(20, 0, -200)), F16)
    local expectedSideForceN = result.dynamicPressure * F16.wingAreaM2 * F16.sideForcePerBeta * result.betaRad
    TestKit.expectTrue(expectedSideForceN < 0, "standard CY beta sign gives a leftward force")
    local rightAxis = Vec3.new(1, 0, 0)
    local sideForceAlongRight = Vec3.dot(result.forceBody, rightAxis)
    TestKit.expectTrue(sideForceAlongRight < 0, "side force points toward body -X")
end)

TestKit.test("positive beta yaws the nose into the wind", function()
    local result = Aerodynamics.compute(bodyVelocityState(Vec3.new(20, 0, -200)), F16)
    local noseMotion = Vec3.cross(result.momentBody, Vec3.new(0, 0, -1))
    TestKit.expectTrue(noseMotion.x > 0, "nose moves toward +X, into the wind from the right")
end)

local function alphaState(aoaRad: number, speed: number): Types.FlightState
    return bodyVelocityState(Vec3.new(0, -speed * math.sin(aoaRad), -speed * math.cos(aoaRad)))
end

TestKit.test("pitch moment is continuous across alpha +-180 deg", function()
    local speed = 60
    local nearPositive = Aerodynamics.compute(alphaState(math.rad(179.9), speed), F16)
    local nearNegative = Aerodynamics.compute(alphaState(math.rad(-179.9), speed), F16)
    TestKit.expectNear(nearPositive.aoaRad, math.rad(179.9), 1e-9)
    TestKit.expectNear(nearNegative.aoaRad, math.rad(-179.9), 1e-9)
    local referenceMoment = nearPositive.dynamicPressure * F16.wingAreaM2 * F16.meanChordM
    local jump = math.abs(nearPositive.momentBody.x - nearNegative.momentBody.x)
    TestKit.expectTrue(jump < 0.01 * referenceMoment, "pitch moment jump below 1% of q S c")
end)

TestKit.test("aero force is continuous across alpha +-180 deg", function()
    local speed = 60
    local nearPositive = Aerodynamics.compute(alphaState(math.rad(179.9), speed), F16)
    local nearNegative = Aerodynamics.compute(alphaState(math.rad(-179.9), speed), F16)
    local referenceForce = nearPositive.dynamicPressure * F16.wingAreaM2
    local jump = Vec3.length(Vec3.sub(nearPositive.forceBody, nearNegative.forceBody))
    TestKit.expectTrue(jump < 0.01 * referenceForce, "force jump below 1% of q S")
end)

TestKit.test("pitch stability restores toward zero alpha at 90 deg", function()
    local result = Aerodynamics.compute(alphaState(math.rad(90), 60), F16)
    TestKit.expectTrue(result.momentBody.x < 0, "nose-down moment at alpha 90 deg")
end)

TestKit.test("zero_airspeed_is_finite", function()
    local stopped = Aerodynamics.compute(bodyVelocityState(Vec3.zero), F16)
    expectResultFinite(stopped, "zero velocity")
    TestKit.expectEqual(stopped.aoaRad, 0)
    TestKit.expectEqual(stopped.betaRad, 0)
    local creeping = Aerodynamics.compute(bodyVelocityState(Vec3.new(0, -1e-12, 0)), F16)
    expectResultFinite(creeping, "velocity -1e-12 along body Y")
    TestKit.expectEqual(creeping.aoaRad, 0)
    TestKit.expectEqual(creeping.betaRad, 0)
end)

TestKit.test("zero airspeed with body rates stays finite", function()
    local state = bodyVelocityState(Vec3.zero)
    state.bodyRate = Vec3.new(2, -3, 4)
    expectResultFinite(Aerodynamics.compute(state, F16), "zero velocity with rates")
end)

TestKit.test("out_of_range_alpha_is_finite", function()
    local upBodyY = Aerodynamics.compute(bodyVelocityState(Vec3.new(0, 150, 0)), F16)
    expectResultFinite(upBodyY, "velocity along +body Y")
    TestKit.expectNear(upBodyY.aoaRad, math.rad(-90), 1e-12)
    local downBodyY = Aerodynamics.compute(bodyVelocityState(Vec3.new(0, -150, 0)), F16)
    expectResultFinite(downBodyY, "velocity along -body Y")
    TestKit.expectNear(downBodyY.aoaRad, math.rad(90), 1e-12)
    local speedOfSound = Atmosphere.speedOfSoundAt(SEA_LEVEL_METERS)
    local supersonic = Aerodynamics.compute(levelState(2.5 * speedOfSound, math.rad(10)), F16)
    expectResultFinite(supersonic, "Mach 2.5")
    TestKit.expectNear(supersonic.mach, 2.5, 1e-12)
    expectResultFinite(Aerodynamics.compute(bodyVelocityState(Vec3.new(0, 0, 300)), F16), "flying backwards")
end)

local AIRBRAKE_CHECK_AOA_RAD = math.rad(10)
local AIRBRAKE_CHECK_BETA_RAD = math.rad(5)
local AIRBRAKE_CHECK_SPEED = 200
local AIRBRAKE_FORCE_TOLERANCE_NEWTONS = 1e-6

local function airflowDirectionBody(aoaRad: number, betaRad: number): Vec3.Vec3
    return Vec3.new(
        math.sin(betaRad),
        -math.sin(aoaRad) * math.cos(betaRad),
        -math.cos(aoaRad) * math.cos(betaRad)
    )
end

TestKit.test("airbrake force opposes the airflow with magnitude Cd q S", function()
    local airflow = airflowDirectionBody(AIRBRAKE_CHECK_AOA_RAD, AIRBRAKE_CHECK_BETA_RAD)
    local aero = Aerodynamics.compute(bodyVelocityState(Vec3.scale(airflow, AIRBRAKE_CHECK_SPEED)), F16)
    local force = Aerodynamics.airbrakeForceBody(aero, F16)
    local expectedMagnitude = F16.airbrakeDragCoefficient * aero.dynamicPressure * F16.wingAreaM2
    TestKit.expectTrue(expectedMagnitude > 0, "airbrake drag is positive")
    TestKit.expectNear(Vec3.dot(force, airflow), -expectedMagnitude, AIRBRAKE_FORCE_TOLERANCE_NEWTONS)
    TestKit.expectNear(Vec3.length(Vec3.cross(force, airflow)), 0, AIRBRAKE_FORCE_TOLERANCE_NEWTONS)
end)

TestKit.test("airbrake force is zero at zero airspeed", function()
    local aero = Aerodynamics.compute(bodyVelocityState(Vec3.zero), F16)
    local force = Aerodynamics.airbrakeForceBody(aero, F16)
    TestKit.expectEqual(Vec3.length(force), 0)
end)
