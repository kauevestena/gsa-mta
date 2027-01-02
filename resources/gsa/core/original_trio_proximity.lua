-- Source-pinned Trio placement and horn request, before later countdown.
-- No scheduler, game object, native sound, camera or survey mutation.
GSA=GSA or {}
local M={}
GSA.originalTrioProximity=M
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<math.huge end
local function xyz(v)return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
function M.advance(tick,pos,event,visible,calm,skip,dt,cooldown,stress,fled)
    if not finite(tick) or tick<0 or tick~=math.floor(tick) or not xyz(pos)
        or type(visible)~='boolean' or type(calm)~='boolean' or type(skip)~='boolean'
        or not finite(dt) or dt<0 or not finite(cooldown) or cooldown<0
        or not finite(stress) or stress<0 or stress>100 or type(fled)~='boolean' then return nil end
    local out={horn=false,cooldown=cooldown,stress=stress}
    if skip then return out end
    if not calm and event=='trio' and visible then
        local phase=tick*(pos[2]<7400090 and .015 or .02)
        if pos[2]<7400090 then out.center={500118+math.sin(phase)*68,7399989.5,100}
        else out.center={500240+math.sin(phase)*35,7400236,100} end
        out.yaw=math.cos(phase)>=0 and -1 or 1
        local dx,dy=pos[1]-out.center[1],pos[2]-out.center[2]
        if dx*dx+dy*dy<13*13 and cooldown<=0 then
            out.horn=true;out.cooldown=3.5
            if not fled then out.stress=math.min(100,stress+10) end
        end
    end
    out.cooldown=math.max(0,out.cooldown-dt)
    return out
end
return M
