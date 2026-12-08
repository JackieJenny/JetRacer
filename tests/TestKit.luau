--!strict
local TestKit = {}

local passedCount = 0
local failedCount = 0

function TestKit.test(name: string, body: () -> ())
    local succeeded, failureMessage = pcall(body)
    if succeeded then
        passedCount += 1
    else
        failedCount += 1
        print(string.format("FAIL %s: %s", name, tostring(failureMessage)))
    end
end

function TestKit.expectEqual(actual: any, expected: any)
    if actual ~= expected then
        error(string.format("expected %s, got %s", tostring(expected), tostring(actual)), 2)
    end
end

function TestKit.expectNear(actual: number, expected: number, tolerance: number)
    if not (math.abs(actual - expected) <= tolerance) then
        error(string.format("expected %.12g to be within %.12g of %.12g", actual, tolerance, expected), 2)
    end
end

function TestKit.expectTrue(value: boolean, label: string)
    if not value then
        error(string.format("expected true: %s", label), 2)
    end
end

function TestKit.expectFinite(value: number, label: string)
    if value ~= value or value == math.huge or value == -math.huge then
        error(string.format("expected finite number: %s (got %s)", label, tostring(value)), 2)
    end
end

function TestKit.summary(): (number, number)
    return passedCount, failedCount
end

return TestKit
