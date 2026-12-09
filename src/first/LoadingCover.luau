--!strict
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local COVER_GUI_NAME = "LoadingCover"
local COVER_DISPLAY_ORDER = 100
local COVER_COLOR = Color3.fromRGB(12, 10, 9)
local MESSAGE_COLOR = Color3.fromRGB(235, 225, 210)
local MESSAGE_FONT = Enum.Font.Code
local MESSAGE_TEXT_SIZE = 28
local OPAQUE_TRANSPARENCY = 0
local CLEAR_TRANSPARENCY = 1

type Cover = { screenGui: ScreenGui, backdrop: Frame, message: TextLabel }

local LoadingCover = {}

LoadingCover.JOIN_MESSAGE = "Loading canyon…"

local activeCover: Cover? = nil

local function createCover(): Cover
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = COVER_GUI_NAME
    screenGui.IgnoreGuiInset = true
    screenGui.ResetOnSpawn = false
    screenGui.DisplayOrder = COVER_DISPLAY_ORDER

    local backdrop = Instance.new("Frame")
    backdrop.Size = UDim2.fromScale(1, 1)
    backdrop.BackgroundColor3 = COVER_COLOR
    backdrop.BorderSizePixel = 0
    backdrop.Parent = screenGui

    local message = Instance.new("TextLabel")
    message.Size = UDim2.fromScale(1, 1)
    message.BackgroundTransparency = CLEAR_TRANSPARENCY
    message.Font = MESSAGE_FONT
    message.TextSize = MESSAGE_TEXT_SIZE
    message.TextColor3 = MESSAGE_COLOR
    message.Parent = backdrop

    local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
    screenGui.Parent = playerGui
    return { screenGui = screenGui, backdrop = backdrop, message = message }
end

local function ensureCover(): Cover
    local cover = activeCover
    if cover then
        return cover
    end
    local created = createCover()
    activeCover = created
    return created
end

local function setTransparency(cover: Cover, transparency: number)
    cover.backdrop.BackgroundTransparency = transparency
    cover.message.TextTransparency = transparency
end

local function tweenTransparency(cover: Cover, transparency: number, seconds: number)
    if seconds <= 0 then
        setTransparency(cover, transparency)
        return
    end
    local tweenInfo = TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
    local backdropTween =
        TweenService:Create(cover.backdrop, tweenInfo, { BackgroundTransparency = transparency })
    local messageTween = TweenService:Create(cover.message, tweenInfo, { TextTransparency = transparency })
    backdropTween:Play()
    messageTween:Play()
    backdropTween.Completed:Wait()
end

function LoadingCover.show(message: string)
    local cover = ensureCover()
    cover.message.Text = message
    setTransparency(cover, OPAQUE_TRANSPARENCY)
    cover.screenGui.Enabled = true
end

function LoadingCover.fadeIn(seconds: number, message: string)
    local cover = ensureCover()
    cover.message.Text = message
    cover.screenGui.Enabled = true
    tweenTransparency(cover, OPAQUE_TRANSPARENCY, seconds)
end

function LoadingCover.fadeOut(seconds: number)
    local cover = ensureCover()
    tweenTransparency(cover, CLEAR_TRANSPARENCY, seconds)
    cover.screenGui.Enabled = false
end

return LoadingCover
