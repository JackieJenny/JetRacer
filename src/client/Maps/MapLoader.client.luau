--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapContract = require(Shared.MapContract)
local CanyonMap = require(script.Parent.CanyonMap)
local TestArea = require(script.Parent.TestArea)

local MAP_BUILDERS: { [string]: () -> () } = {
    Canyon = CanyonMap.build,
    TestArea = TestArea.build,
}

local function selectedMapBuilder(): () -> ()
    local selected = workspace:GetAttribute(MapContract.SELECTED_MAP_ATTRIBUTE)
    local builder = if typeof(selected) == "string" then MAP_BUILDERS[selected] else nil
    if builder == nil then
        error(
            string.format(
                "Workspace attribute %s is %q; set it to Canyon or TestArea",
                MapContract.SELECTED_MAP_ATTRIBUTE,
                tostring(selected)
            )
        )
    end
    return builder
end

selectedMapBuilder()()
