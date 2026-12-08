--!strict
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CollisionGroups = require(Shared.CollisionGroups)
local TestArea = require(script.Parent.TestArea)

Players.CharacterAutoLoads = false

PhysicsService:RegisterCollisionGroup(CollisionGroups.JETS)
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.JETS, CollisionGroups.DEFAULT, false)
PhysicsService:CollisionGroupSetCollidable(CollisionGroups.JETS, CollisionGroups.JETS, false)

TestArea.build()
