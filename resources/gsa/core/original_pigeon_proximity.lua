-- Source-pinned original live pigeon proximity; detached physical step.
-- The existing lens tracker owns persistent obstruction and cleaning.
GSA=GSA or {}
local P={}
GSA.originalPigeonProximity=P
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<math.huge end
local function xyz(v)return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
function P.new()return {dwell=0,cooldown=0} end
function P.flock(position)
    if not xyz(position) then return nil end
    if position[2]<7400090 then return {math.max(500060,math.min(500190,position[1])),7399996,102.6} end
    return {500350,7400380,103.5}
end
function P.step(prior,input)
    if type(prior)~='table' or not finite(prior.dwell) or prior.dwell<0 or prior.dwell>=1.6
        or not finite(prior.cooldown) or prior.cooldown<0 or prior.cooldown>25
        or type(input)~='table' or not xyz(input.position) or not finite(input.dt_s) or input.dt_s<0
        or type(input.visible)~='boolean' or type(input.calm)~='boolean' or type(input.smoke)~='boolean'
        or (input.event~=nil and input.event~='pigeon' and input.event~='marathon' and input.event~='trio') then return nil end
    local next={dwell=prior.dwell,cooldown=prior.cooldown}
    local flock,trigger=nil,false
    if input.smoke then return next,trigger,flock end
    local dt=input.dt_s
    if input.calm or not input.event then next.dwell=0
    elseif input.event=='pigeon' and input.visible then
        flock=P.flock(input.position)
        local dx,dy=input.position[1]-flock[1],input.position[2]-flock[2]
        if dx*dx+dy*dy<=5.5*5.5 and next.cooldown<=0 then
            next.dwell=next.dwell+dt
            if next.dwell>=1.6 then next.dwell,next.cooldown,trigger=0,25,true end
        else next.dwell=math.max(0,next.dwell-dt) end
    end
    -- The original city calls early street cooldowns AFTER proximity.
    next.cooldown=math.max(0,next.cooldown-dt)
    return next,trigger,flock
end
