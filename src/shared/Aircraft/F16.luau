--!strict
local Lookup = require("../Math/Lookup")
local Types = require("../Types")
local Vec3 = require("../Math/Vec3")

type LiftRow = { alphaDegrees: number, liftAtEachMach: { number } }

local MACH_BREAKPOINTS = { 0, 0.6, 0.9, 1.2, 2.0 }

local MEASURED_LIFT_ROWS: { LiftRow } = {
    { alphaDegrees = -20, liftAtEachMach = { -0.90, -0.90, -0.85, -0.75, -0.55 } },
    { alphaDegrees = -10, liftAtEachMach = { -0.60, -0.65, -0.70, -0.55, -0.38 } },
    { alphaDegrees = -5, liftAtEachMach = { -0.25, -0.28, -0.32, -0.28, -0.19 } },
    { alphaDegrees = 0, liftAtEachMach = { 0.10, 0.10, 0.08, 0.04, 0.00 } },
    { alphaDegrees = 5, liftAtEachMach = { 0.45, 0.48, 0.50, 0.36, 0.20 } },
    { alphaDegrees = 10, liftAtEachMach = { 0.80, 0.86, 0.90, 0.68, 0.40 } },
    { alphaDegrees = 15, liftAtEachMach = { 1.10, 1.16, 1.18, 0.96, 0.58 } },
    { alphaDegrees = 20, liftAtEachMach = { 1.33, 1.38, 1.36, 1.16, 0.74 } },
    { alphaDegrees = 25, liftAtEachMach = { 1.50, 1.52, 1.46, 1.30, 0.88 } },
    { alphaDegrees = 30, liftAtEachMach = { 1.60, 1.60, 1.50, 1.38, 1.00 } },
    { alphaDegrees = 35, liftAtEachMach = { 1.65, 1.62, 1.48, 1.40, 1.08 } },
    { alphaDegrees = 40, liftAtEachMach = { 1.58, 1.54, 1.42, 1.36, 1.10 } },
    { alphaDegrees = 45, liftAtEachMach = { 1.42, 1.38, 1.30, 1.26, 1.06 } },
    { alphaDegrees = 50, liftAtEachMach = { 1.25, 1.22, 1.16, 1.12, 0.98 } },
    { alphaDegrees = 60, liftAtEachMach = { 0.95, 0.93, 0.90, 0.88, 0.80 } },
    { alphaDegrees = 70, liftAtEachMach = { 0.62, 0.61, 0.60, 0.58, 0.54 } },
    { alphaDegrees = 80, liftAtEachMach = { 0.30, 0.30, 0.29, 0.28, 0.26 } },
    { alphaDegrees = 90, liftAtEachMach = { 0.00, 0.00, 0.00, 0.00, 0.00 } },
}

local ZERO_LIFT_DRAG_MACH_BREAKPOINTS = { 0, 0.6, 0.8, 0.9, 1.0, 1.05, 1.2, 1.5, 2.0 }
local ZERO_LIFT_DRAG_AT_EACH_MACH = { 0.0175, 0.0175, 0.0180, 0.0220, 0.0380, 0.0420, 0.0440, 0.0420, 0.0380 }

local MILITARY_THRUST_N_AT_EACH_MACH = { 79000, 76000, 74000, 66000, 50000 }
local AFTERBURNER_THRUST_N_AT_EACH_MACH = { 129000, 136000, 141000, 128000, 110000 }

local WING_SPAN_M = 9.144
local MODEL_LENGTH_M = 15
local MODEL_BELLY_BELOW_PIVOT_M = 0.8
local MODEL_FIN_TIP_ABOVE_PIVOT_M = 3.7

local FLAT_PLATE_PEAK_LIFT = 0.9
local REVERSED_FLOW_STEP_DEGREES = 15
local NEGATIVE_FLAT_PLATE_FIRST_DEGREES = -180
local NEGATIVE_FLAT_PLATE_LAST_DEGREES = -45
local POSITIVE_FLAT_PLATE_FIRST_DEGREES = 105
local POSITIVE_FLAT_PLATE_LAST_DEGREES = 180
local NEGATIVE_MACH_SCALE_REFERENCE_DEGREES = -20
local POSITIVE_MACH_SCALE_REFERENCE_DEGREES = 80

local function measuredRowAt(alphaDegrees: number): LiftRow
    for _, row in MEASURED_LIFT_ROWS do
        if row.alphaDegrees == alphaDegrees then
            return row
        end
    end
    error("no measured lift row at " .. alphaDegrees .. " deg")
end

local function machScaleOf(referenceRow: LiftRow): { number }
    local lowMachLift = referenceRow.liftAtEachMach[1]
    local scaleAtEachMach: { number } = {}
    for index, lift in referenceRow.liftAtEachMach do
        scaleAtEachMach[index] = lift / lowMachLift
    end
    return scaleAtEachMach
end

local function flatPlateLiftAt(alphaDegrees: number): number
    return FLAT_PLATE_PEAK_LIFT * math.sin(math.rad(2 * alphaDegrees))
end

local function flatPlateRows(firstDegrees: number, lastDegrees: number, referenceDegrees: number): { LiftRow }
    local scaleAtEachMach = machScaleOf(measuredRowAt(referenceDegrees))
    local rows: { LiftRow } = {}
    for alphaDegrees = firstDegrees, lastDegrees, REVERSED_FLOW_STEP_DEGREES do
        local lowMachLift = flatPlateLiftAt(alphaDegrees)
        local liftAtEachMach: { number } = {}
        for index, scale in scaleAtEachMach do
            liftAtEachMach[index] = lowMachLift * scale
        end
        table.insert(rows, { alphaDegrees = alphaDegrees, liftAtEachMach = liftAtEachMach })
    end
    return rows
end

local function fullCircleLiftRows(): { LiftRow }
    local rows = flatPlateRows(
        NEGATIVE_FLAT_PLATE_FIRST_DEGREES,
        NEGATIVE_FLAT_PLATE_LAST_DEGREES,
        NEGATIVE_MACH_SCALE_REFERENCE_DEGREES
    )
    table.move(MEASURED_LIFT_ROWS, 1, #MEASURED_LIFT_ROWS, #rows + 1, rows)
    local positiveRows = flatPlateRows(
        POSITIVE_FLAT_PLATE_FIRST_DEGREES,
        POSITIVE_FLAT_PLATE_LAST_DEGREES,
        POSITIVE_MACH_SCALE_REFERENCE_DEGREES
    )
    table.move(positiveRows, 1, #positiveRows, #rows + 1, rows)
    return rows
end

local function buildLiftCoefficientTable(rows: { LiftRow }): Types.Table2D
    local alphaBreakpointsRad: { number } = {}
    local liftValues: { { number } } = {}
    for index, row in rows do
        alphaBreakpointsRad[index] = math.rad(row.alphaDegrees)
        liftValues[index] = row.liftAtEachMach
    end
    return Lookup.table2D(alphaBreakpointsRad, MACH_BREAKPOINTS, liftValues)
end

local F16: Types.AircraftConfig = {
    id = "F16",
    massKg = 9295,
    wingAreaM2 = 27.87,
    wingSpanM = WING_SPAN_M,
    meanChordM = 3.45,
    inertia = { xx = 12875, yy = 75674, zz = 85552, xz = 1331 },
    liftCoefficient = buildLiftCoefficientTable(fullCircleLiftRows()),
    liftScale = 1.4,
    sideForcePerBeta = -1.15,
    zeroLiftDrag = Lookup.table1D(ZERO_LIFT_DRAG_MACH_BREAKPOINTS, ZERO_LIFT_DRAG_AT_EACH_MACH),
    inducedDragFactor = 0.14,
    highAlphaDragCoefficient = 1.2,
    airbrakeDragCoefficient = 0.4,
    pitchStability = -0.3,
    yawStability = 0.12,
    rollDamping = -0.4,
    pitchDamping = -5.5,
    yawDamping = -0.35,
    controlPower = { pitch = 0.8, roll = 0.11, yaw = 0.07 },
    maxDeflectionRad = { pitch = math.rad(25), roll = math.rad(21.5), yaw = math.rad(30) },
    actuatorRateRadPerSec = math.rad(120),
    militaryThrustN = Lookup.table1D(MACH_BREAKPOINTS, MILITARY_THRUST_N_AT_EACH_MACH),
    afterburnerThrustN = Lookup.table1D(MACH_BREAKPOINTS, AFTERBURNER_THRUST_N_AT_EACH_MACH),
    boostThrustMultiplier = 2,
    spoolTimeConstantSec = 1.5,
    fbw = { maxPositiveG = 12, maxNegativeG = -4, maxAoaRad = math.rad(28), maxRollRateRadPerSec = 5.5 },
    airbrakeFbw = {
        maxPositiveG = 20,
        maxNegativeG = -4,
        maxAoaRad = math.rad(35),
        maxRollRateRadPerSec = 5.5,
    },
    airframe = {
        positiveDamageOnsetG = 15,
        negativeDamageOnsetG = -5,
        damagePerGPerSecond = 0.10,
        fullProximityMeters = 10,
        proximityRangeMeters = 100,
        healPerSecond = 0.15,
        boostDamagePerSecond = 0.15,
    },
    collisionBox = {
        sizeM = Vec3.new(
            WING_SPAN_M,
            MODEL_BELLY_BELOW_PIVOT_M + MODEL_FIN_TIP_ABOVE_PIVOT_M,
            MODEL_LENGTH_M
        ),
        centerOffsetM = Vec3.new(0, (MODEL_FIN_TIP_ABOVE_PIVOT_M - MODEL_BELLY_BELOW_PIVOT_M) / 2, 0),
    },
    flightModelVersion = 2,
}

return F16
