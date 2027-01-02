-- Source-pinned original early street dogs, distinct from bicycle coordinator.
-- Unobstructed ENU trace only: host collision, terrain and effects are not modeled.
GSA=GSA or {}
local P={}
GSA.originalEarlyAlleyDogs=P
local homes={
    {'street_dog_commerce',500096,7400002,100},
    {'street_dog_drainage',500172,7400138,100},
    {'street_dog_sidewalk',500120,7400306.5,100}
}
local modes={OnFoot=true,Handcart=true,Bicycle=true,Scooter=true,Car=true,Kombi=true,Pickup=true,Van=true}
local early={OnFoot=true,Handcart=true,Bicycle=true,Scooter=true}
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<math.huge end
local function xyz(v)return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
local function nonnegative(v)return finite(v) and v>=0 end
local function home(h)return {h[2],h[3],h[4]} end
local function distance(a,b)
    local dx,dy=a[1]-b[1],a[2]-b[2]
    return math.sqrt(dx*dx+dy*dy)
end
function P.positions()
    local out={}
    for i,h in ipairs(homes) do out[i]={h[1],h[2],h[3],h[4]} end
    return out
end
function P.new()
    local out={}
    for i,h in ipairs(homes) do
        out[i]={id=h[1],active=false,elapsed=0,cooldown=0,bark_cooldown=0,position=home(h),contact=false}
    end
    return out
end
local function copy_prior(prior)
    if type(prior)~='table' or #prior~=#homes then return nil end
    local out,active={},0
    for i,h in ipairs(homes) do
        local d=prior[i]
        if type(d)~='table' or d.id~=h[1] or type(d.active)~='boolean' or type(d.contact)~='boolean'
            or not nonnegative(d.elapsed) or not nonnegative(d.cooldown) or d.cooldown>35
            or not nonnegative(d.bark_cooldown) or d.bark_cooldown>2.1 or not xyz(d.position) then return nil end
        if d.active then active=active+1 end
        out[i]={id=d.id,active=d.active,elapsed=d.elapsed,cooldown=d.cooldown,bark_cooldown=d.bark_cooldown,
            position={d.position[1],d.position[2],d.position[3]},contact=d.contact}
    end
    if active>1 then return nil end
    return out,active
end
-- Original direct E pacification. No clock or other effect advances.
function P.pacify(prior)
    local out=copy_prior(prior)
    if not out then return nil end
    for i,d in ipairs(out) do
        if d.active then
            d.active,d.cooldown,d.position=false,35,home(homes[i])
            return out,true
        end
    end
    return out,false
end
function P.step(prior,input)
    if type(input)~='table' or not nonnegative(input.dt_s) or not xyz(input.position)
        or not modes[input.mode] or type(input.protected)~='boolean' or type(input.fled)~='boolean' then return nil end
    local out,active=copy_prior(prior)
    if not out then return nil end
    local events={}
    for i=1,#homes do events[i]={warning=false,bark=false,contact=false} end
    local dt=input.dt_s
    for i,h in ipairs(homes) do
        local d,e=out[i],events[i]
        local anchor=home(h)
        d.cooldown=math.max(0,d.cooldown-dt)
        d.bark_cooldown=math.max(0,d.bark_cooldown-dt)
        if input.protected or input.fled or not early[input.mode] then
            if d.active then d.active=false;d.position=anchor;active=active-1 end
        else
            if not d.active and d.cooldown<=0 and distance(input.position,anchor)<=15 and active==0 then
                d.active,d.elapsed,d.contact,d.position,d.bark_cooldown=true,0,false,anchor,1.6
                e.warning,e.bark=true,true;active=active+1
            end
            if d.active then
                d.elapsed=d.elapsed+dt
                if not finite(d.elapsed) then return nil end
                local len=distance(input.position,d.position)
                if len>24 or d.elapsed>=10 then
                    d.active,d.cooldown,d.position=false,35,anchor;active=active-1
                else
                    if d.bark_cooldown<=0 then d.bark_cooldown,e.bark=2.1,true end
                    if d.elapsed>=2.5 then
                        if len>.8 then
                            local dx,dy=input.position[1]-d.position[1],input.position[2]-d.position[2]
                            d.position={d.position[1]+dx/len*2.6*dt,d.position[2]+dy/len*2.6*dt,d.position[3]}
                        end
                        -- Original tests the pre-movement len, once per activation.
                        if not d.contact and len<1.65 then
                            d.contact,e.contact=true,true
                            e.stumble_s,e.blur_floor_s,e.stress_increment=1.2,.9,20
                            e.throttle_cap,e.brake_floor=.25,.4
                        end
                    end
                end
            end
        end
    end
    return out,events
end
