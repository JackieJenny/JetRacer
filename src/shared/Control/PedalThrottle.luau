--!strict
local Engine = require("../FlightModel/Engine")

local PedalThrottle = {
    CRUISE_THROTTLE = Engine.AFTERBURNER_THRESHOLD,
    FULL_THROTTLE = 1,
    IDLE_THROTTLE = 0,
}

function PedalThrottle.setting(accelerateHeld: boolean, brakeHeld: boolean): number
    if accelerateHeld then
        return PedalThrottle.FULL_THROTTLE
    elseif brakeHeld then
        return PedalThrottle.IDLE_THROTTLE
    end
    return PedalThrottle.CRUISE_THROTTLE
end

return PedalThrottle
