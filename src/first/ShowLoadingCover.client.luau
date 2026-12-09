--!strict
local ReplicatedFirst = game:GetService("ReplicatedFirst")

local LoadingCover = require(script.Parent.LoadingCover)

LoadingCover.show(LoadingCover.JOIN_MESSAGE)
ReplicatedFirst:RemoveDefaultLoadingScreen()
