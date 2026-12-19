-- Fixed player-facing examples using the original city wagon sensor model.
-- The overhead screen is a synthetic geometry exercise, never a map reading.
-- No position estimate, capture, lane result or credit is exposed.
local L={}
GSA.bus_signal_lesson=L
local G=GSA.bus_gnss_observation
local errors={multipath_enu_m={0,0,0},common_enu_m={0,0,0},unit_draw={.4,-.3,.25}}
local cases={
    {'Open sky, moving forward',nil,1},
    {'Partly blocked, moving forward',2.3,1},
    {'Mostly blocked, moving forward',1.2,1},
    {'Open sky, reversing',nil,-1},
    {'Unverified sky',nil,1,true},
}

-- Ground is the exercise's ENU origin. A flat screen at 4.8 m Up
-- has a square opening centered above the 1.8 m sky probe. A ray
-- through the opening is clear; a ray striking the screen is blocked.
local function trace(opening,unknown)
    return function(origin,endpoint,index)
        if unknown and index==12 then return nil end
        if not opening then return {state='clear'} end
        local dx,dy,dz=endpoint[1]-origin[1],endpoint[2]-origin[2],endpoint[3]-origin[3]
        local fraction=(4.8-origin[3])/dz
        if fraction<=0 or fraction>1 then return nil end
        local x,y=origin[1]+fraction*dx,origin[2]+fraction*dy
        if math.abs(x)<=opening and math.abs(y)<=opening then return {state='clear'} end
        return {state='blocked',distance_m=fraction*math.sqrt(dx*dx+dy*dy+dz*dz),material='concrete'}
    end
end

function L.examples()
    local lines={}
    for i,case in ipairs(cases) do
        local fix,_,sky=G.synthesize_from_sky_replay(i,{0,0,1.8},{0,0,0},trace(case[2],case[4]),errors)
        if sky and sky.status=='incomplete' then
            lines[#lines+1]=string.format('%s (%d/%d directions missing): no estimate; not a modeled signal loss.',
                case[1],sky.unknown_rays,sky.ray_count)
        elseif fix then
            local heading=assert(G.synthesize_heading(i,0,{0,case[3],0},fix,.25))
            local readable_fix='GNSS unavailable'
            if fix.solution=='observed' then
                readable_fix=string.format('GNSS noise σ %.1f m per coordinate',fix.sigma_m)
            end
            local readable_heading=heading.solution=='observed' and 'fresh heading' or 'no fresh heading'
            lines[#lines+1]=string.format('%s (%d/%d): %s; %s.',
                case[1],sky.open_rays,sky.ray_count,readable_fix,readable_heading)
        end
    end
    return lines
end
