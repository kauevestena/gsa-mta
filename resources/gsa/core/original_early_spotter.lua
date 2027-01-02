-- Original fictional early-spotter state, pinned to GSA 1db0140b.
-- Positions are original ENU coordinates; the host supplies its own origin.
GSA=GSA or {}
local P={}
GSA.originalEarlySpotter=P
local rows={
    {'spotter_commerce_west',500058,7400002.6,100,'TERRA PLANA'},
    {'spotter_commerce_mid',500152,7400002.6,100,'MAPA 1974'},
    {'spotter_drainage',500315,7400138.8,100,'MAPAFÁCIL'},
    {'spotter_signs',500330,7400360.8,100,'SEM GPS!'}
}
local function finite(v) return type(v)=='number' and v==v and math.abs(v)<math.huge end
local function xyz(v) return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
function P.positions()
    local out={}
    for _,r in ipairs(rows) do out[#out+1]={id=r[1],position={r[2],r[3],r[4]},banner=r[5]} end
    return out
end
function P.new()
    return {attention=0,cooldown=0,warning=false,active=nil}
end
function P.nearest(position,spotters)
    if not xyz(position) or type(spotters)~='table' then return nil end
    local nearest,dist=nil,15
    for _,sp in ipairs(spotters) do
        if type(sp)~='table' or type(sp.id)~='string' or not xyz(sp.position) then return nil end
        local dx,dy=position[1]-sp.position[1],position[2]-sp.position[2]
        local d=math.sqrt(dx*dx+dy*dy)
        if d<dist then nearest,dist=sp.id,d end
    end
    return nearest,dist
end
function P.step(prior,input,spotters)
    if type(prior)~='table' or not finite(prior.attention) or prior.attention<0
        or not finite(prior.cooldown) or prior.cooldown<0 or prior.cooldown>35
        or type(prior.warning)~='boolean' or (prior.active~=nil and type(prior.active)~='string')
        or type(input)~='table' or not finite(input.dt_s) or input.dt_s<0
        or type(input.collecting)~='boolean' or type(input.protected)~='boolean'
        or not xyz(input.position) then return nil end
    local next={attention=prior.attention,cooldown=math.max(0,prior.cooldown-input.dt_s),
        warning=prior.warning,active=prior.active}
    local nearest,dist=P.nearest(input.position,spotters)
    if not dist then return nil end
    local events={warning=false,flyer=false}
    if nearest and input.collecting and not input.protected and next.cooldown<=0 then
        next.active=nearest
        next.attention=next.attention+input.dt_s
        if not finite(next.attention) then return nil end
        if next.attention>=1 and not next.warning then
            next.warning,events.warning=true,true
        end
        if next.attention>=4.2 and dist<=14 then
            next.attention,next.warning,next.cooldown,events.flyer=0,false,35,true
        end
    else
        next.attention=math.max(0,next.attention-1.5*input.dt_s)
        if next.attention<=.1 then next.warning,next.active=false,nil end
    end
    return next,events
end
