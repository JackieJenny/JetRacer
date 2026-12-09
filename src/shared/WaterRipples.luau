--!strict
local STUDS_PER_TILE = 240

local WaterRipples = {
    TEXTURE_NAME = "WaterRipples",
    TEXTURE = "rbxasset://textures/water/normal_01.dds",
    STUDS_PER_TILE = STUDS_PER_TILE,
    OVERLAY_TRANSPARENCY = 0.5,
}

function WaterRipples.continuousOffsetStuds(faceOriginAlongAxisStuds: number): number
    return faceOriginAlongAxisStuds % STUDS_PER_TILE
end

return WaterRipples
