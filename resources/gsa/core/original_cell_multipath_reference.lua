-- Prepared original cell-local bias examples; no live RNG, coordinates or receiver state.
GSA=GSA or {}
local A={}
GSA.originalCellMultipathReference=A
local function finite(x) return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge end
function A.evaluate(row,u)
    local null=GSA.codec.null
    if type(row)~='table' or type(row.seed_hex)~='string' or #row.seed_hex~=16
        or not row.seed_hex:match('^[0-9a-f]+$') or type(row.cell_id)~='string'
        or not row.cell_id:match('%S') or not finite(row.amplitude_m) or row.amplitude_m<0
        or not finite(row.facade_factor) or row.facade_factor<1 then
        return {accepted=false,multipath_enu_m=null}
    end
    local length=row.amplitude_m*row.facade_factor
    if not finite(length) then return {accepted=false,multipath_enu_m=null} end
    if length==0 then return {accepted=true,angle_rad=null,multipath_enu_m={0,0,0},horizontal_norm_m=0} end
    -- The fixture supplies the original draw. Lua 5.1 does not reconstruct
    -- the 64-bit hash or RNG and never accepts this as a live observation.
    if not finite(u) or u<=0 or u>=1 then return nil end
    local theta=2*math.pi*u
    return {accepted=true,angle_rad=theta,multipath_enu_m={length*math.cos(theta),length*math.sin(theta),0},horizontal_norm_m=length}
end
