--!strict
export type Table1D = { xs: { number }, ys: { number } }
export type Table2D = { xs: { number }, ys: { number }, values: { { number } } }

local MINIMUM_BREAKPOINT_COUNT = 2

local Lookup = {}

local function assertIncreasingBreakpoints(breakpoints: { number }, label: string)
    assert(#breakpoints >= MINIMUM_BREAKPOINT_COUNT, label .. " needs at least two breakpoints")
    for index = 2, #breakpoints do
        assert(breakpoints[index] > breakpoints[index - 1], label .. " breakpoints must strictly increase")
    end
end

local function locate(breakpoints: { number }, value: number): (number, number)
    local lastIndex = #breakpoints
    if value <= breakpoints[1] then
        return 1, 0
    end
    if value >= breakpoints[lastIndex] then
        return lastIndex - 1, 1
    end
    local lowerIndex = lastIndex - 1
    for index = 1, lastIndex - 2 do
        if value < breakpoints[index + 1] then
            lowerIndex = index
            break
        end
    end
    local lower = breakpoints[lowerIndex]
    local upper = breakpoints[lowerIndex + 1]
    return lowerIndex, (value - lower) / (upper - lower)
end

local function lerp(from: number, to: number, fraction: number): number
    return from + (to - from) * fraction
end

function Lookup.table1D(xs: { number }, ys: { number }): Table1D
    assertIncreasingBreakpoints(xs, "x")
    assert(#ys == #xs, "table1D needs one y per x")
    return { xs = table.clone(xs), ys = table.clone(ys) }
end

function Lookup.sample1D(lookupTable: Table1D, x: number): number
    local index, fraction = locate(lookupTable.xs, x)
    return lerp(lookupTable.ys[index], lookupTable.ys[index + 1], fraction)
end

function Lookup.table2D(xs: { number }, ys: { number }, values: { { number } }): Table2D
    assertIncreasingBreakpoints(xs, "x")
    assertIncreasingBreakpoints(ys, "y")
    assert(#values == #xs, "table2D needs one row per x")
    local copiedRows: { { number } } = {}
    for rowIndex, row in values do
        assert(#row == #ys, "table2D needs one value per y in every row")
        copiedRows[rowIndex] = table.clone(row)
    end
    return { xs = table.clone(xs), ys = table.clone(ys), values = copiedRows }
end

function Lookup.sample2D(lookupTable: Table2D, x: number, y: number): number
    local xIndex, xFraction = locate(lookupTable.xs, x)
    local yIndex, yFraction = locate(lookupTable.ys, y)
    local lowerRow = lookupTable.values[xIndex]
    local upperRow = lookupTable.values[xIndex + 1]
    local alongLowerRow = lerp(lowerRow[yIndex], lowerRow[yIndex + 1], yFraction)
    local alongUpperRow = lerp(upperRow[yIndex], upperRow[yIndex + 1], yFraction)
    return lerp(alongLowerRow, alongUpperRow, xFraction)
end

return Lookup
