-- Original city shutter synthesis, not a weather source or mission gate.
GSA=GSA or {}
local A={}
GSA.originalCityCameraEnvironmentReference=A
local function finite(v) return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge end
local function fraction(v) return finite(v) and v>=0 and v<=1 end
function A.evaluate(s)
    if type(s)~='table' or type(s.is_night)~='boolean' or type(s.is_raining)~='boolean'
        or not fraction(s.rain_intensity) or not finite(s.speed_mps)
        or not fraction(s.persistent_obstruction_fraction) then return nil end
    local rain=s.is_raining and s.rain_intensity*math.min(.4,.12+.04*math.abs(s.speed_mps)) or 0
    local effective=math.min(1,s.persistent_obstruction_fraction+rain)
    return {is_night=s.is_night,sun_angle_radians=math.pi/3,base_clipping_fraction=.02,
        base_obstruction_fraction=0,transient_rain_obstruction_fraction=rain,
        effective_obstruction_fraction=effective,lens_obstruction_exceeded=effective>.2}
end
