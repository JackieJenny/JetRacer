--!strict
local Viewport = {}

function Viewport.point(camera: Camera, worldPositionStuds: Vector3): Vector2?
    local viewportPosition = camera:WorldToViewportPoint(worldPositionStuds)
    if viewportPosition.Z <= 0 then
        return nil
    end
    return Vector2.new(viewportPosition.X, viewportPosition.Y)
end

return Viewport
