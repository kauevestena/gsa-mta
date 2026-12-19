-- Prepared Port stop reference observations for a read-only lesson.
-- No live scene, saved observations, product approval or credit.
local L={}
GSA.bus_reconstruction_lesson=L
local R,C,S=GSA.bus_reference_sweep,GSA.camera,GSA.science
local h=math.sqrt(.5)
local target='bus_stop_port_02'
local sensor='camera-360-left'
local direction={0,0,-h,h}
local function norm(v) return math.sqrt(v[1]^2+v[2]^2+v[3]^2) end
local function clear() return false end
local cache=nil

local function recorded_ray(delta,t,bias)
    local physical={time_s=t,position_enu_m={500900,7401070+delta,100},
        body_to_map_xyzw=direction,velocity_enu_mps={0,0,0}}
    local estimate={position_enu_m=S.add(physical.position_enu_m,bias),body_to_map_xyzw=direction}
    local environment={}
    for _,suffix in ipairs({'front','right','back','left','up','down'}) do
        environment['camera-360-'..suffix]={sun_angle_rad=math.pi/2,
            base_clipping_fraction=.02,lens_obstruction_fraction=0}
    end
    local observation=assert(R.observe_at_calendar('car',physical,estimate,36000,clear,environment))
    return assert(R.estimated_ray(observation,sensor,target))
end

function L.examples()
    if not cache then
        local zero={0,0,0}
        local a=recorded_ray(0,.2,zero)
        local _,same=C.triangulate(a,recorded_ray(0,.4,zero))
        local _,shallow=C.triangulate(a,recorded_ray(.3,.5,zero))
        assert(same=='coincident_views' and shallow=='insufficient_parallax')
        local ordinary=assert(C.triangulate(a,recorded_ray(4,.6,zero)))
        local bump={1,-.75,.3}
        local biased=assert(C.triangulate(recorded_ray(0,.2,bump),recorded_ray(4,.6,bump)))
        local gap_change=math.abs(biased.ray_separation_m-ordinary.ray_separation_m)
        assert(gap_change<1e-8)
        cache={
            'Same camera position: two photos still cannot resolve depth.',
            '0.30 m between views: the angle is below the shared 5° minimum.',
            string.format('4.00 m between views: %.1f° convergence; %.2f m ray separation.',
                math.deg(ordinary.convergence_rad),ordinary.ray_separation_m),
            string.format('Give both estimated camera positions the same bias: the stop shifts %.2f m, but ray separation is unchanged.',
                norm(S.sub(biased.enu_m,ordinary.enu_m))),
            'Agreement between rays is not absolute accuracy. Check an independent surveyed point.',
        }
    end
    local lines={}
    for i,line in ipairs(cache) do lines[i]=line end
    return lines
end

-- Three separate check points, never used to fit or correct the estimates.
function L.check_examples()
    local truth={a={500902,7401030,100},b={500903,7401060,101},c={500900,7401090,102}}
    local metric=GSA.bus_inventory.independent_check_accuracy
    local function survey(east,up,include_third)
        local estimated={}
        for id,p in pairs(truth) do
            if include_third or id~='c' then estimated[id]={p[1]+east,p[2],p[3]+up} end
        end
        return metric(truth,estimated)
    end
    local used,unavailable,insufficient=survey(0,0,false)
    local _,boundary,accepted=survey(6,0,true)
    local _,miss,passed=survey(6,3,true)
    assert(unavailable==nil and not insufficient and accepted and not passed)
    return {
        string.format('%d matched surveyed points: not enough to report RMSE (need at least 3).',used),
        string.format('Three points shifted 6 m east: 3D RMSE %.2f m. Meets the 6 m limit.',boundary),
        string.format('Add a 3 m height bias: 3D RMSE %.2f m. Fails, even with every stop imaged.',miss),
        'Keep surveyed check points out of the fit. Image coverage is a separate check.',
    }
end
