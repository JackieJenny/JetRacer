--!strict
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CollisionGroups = require(Shared.CollisionGroups)
local MapContract = require(Shared.MapContract)
local CanyonTerrain = require(script.Parent.Maps.CanyonTerrain)
local TestArea = require(script.Parent.TestArea)

local MAP_BUILDERS: { [string]: () -> () } = {
    Canyon = CanyonTerrain.build,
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

Players.CharacterAutoLoads = false

PhysicsService:RegisterCollisionGroup(CollisionGroups.JETS)
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.JETS, CollisionGroups.DEFAULT, false)
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.JETS, CollisionGroups.JETS, false)

selectedMapBuilder()()
