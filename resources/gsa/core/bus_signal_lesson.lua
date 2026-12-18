-- Fixed player-facing examples using the original city wagon sensor model.
-- Sky counts and velocities are teaching inputs, never current terrain
-- readings. No position estimate, capture, lane result or credit is exposed.
local L={}
GSA.bus_signal_lesson=L
local G=GSA.bus_gnss_observation
local cases={
    {'Open sky, moving forward',32,1},
    {'Partly blocked, moving forward',8,1},
    {'Mostly blocked, moving forward',3,1},
    {'Open sky, reversing',32,-1},
}

function L.examples()
    local lines={}
    for i,case in ipairs(cases) do
        local fix=assert(G.synthesize(i,{0,0,0},{openness=case[2]/32,signal_available=true,
            multipath_enu_m={0,0,0}},{0,0,0},{.4,-.3,.25}))
        local heading=assert(G.synthesize_heading(i,0,{0,case[3],0},fix,.25))
        local readable_fix='GNSS unavailable'
        if fix.solution=='observed' then
            readable_fix=string.format('GNSS noise σ %.1f m per coordinate',fix.sigma_m)
        end
        local readable_heading=heading.solution=='observed' and 'fresh heading' or 'no fresh heading'
        lines[#lines+1]=string.format('%s (%d/32): %s; %s.',case[1],case[2],readable_fix,readable_heading)
    end
    return lines
end
