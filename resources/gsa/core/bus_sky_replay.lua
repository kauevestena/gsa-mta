-- Original city wagon sky sampling geometry with an explicit replay
-- collision witness. A raw MTA client ray miss is not a verified clear ray.
local S={}
GSA.bus_sky_replay=S
local n,range,height=32,250,1.8
local golden=math.pi*(3-math.sqrt(5))
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function point(p)
    return type(p)=='table' and #p==3 and finite(p[1]) and finite(p[2]) and finite(p[3])
end

function S.sample(ground_enu_m,trace)
    if not point(ground_enu_m) or type(trace)~='function' then return nil,'invalid_sky_inputs' end
    local origin={ground_enu_m[1],ground_enu_m[2],ground_enu_m[3]+height}
    if not point(origin) then return nil,'invalid_sky_inputs' end
    local opened,blocked,unknown=0,0,0
    local reflective=false
    for i=0,n-1 do
        local up=(i+.5)/n
        local radius=math.sqrt(1-up*up)
        local az=i*golden
        local endpoint={origin[1]+range*radius*math.cos(az),origin[2]+range*radius*math.sin(az),origin[3]+range*up}
        local ray=trace({origin[1],origin[2],origin[3]},endpoint,i+1)
        if type(ray)=='table' and ray.state=='clear' then
            opened=opened+1
        elseif type(ray)=='table' and ray.state=='blocked' and finite(ray.distance_m)
            and ray.distance_m>=0 and ray.distance_m<=range then
            blocked=blocked+1
            if ray.distance_m<=15 and (ray.material=='metal' or ray.material=='glass') then reflective=true end
        else
            unknown=unknown+1
        end
    end
    local state={open_rays=opened,blocked_rays=blocked,unknown_rays=unknown,ray_count=n}
    if unknown>0 then
        state.status='incomplete'
        return state
    end
    state.status='modeled'
    state.openness=opened/n
    state.signal_available=state.openness>=.1
    state.near_reflective=reflective
    return state
end
