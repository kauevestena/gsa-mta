-- Prepared Port stop reference observations for a read-only lesson.
-- No live scene, saved observations, product approval or credit.
local L={}
GSA.bus_reconstruction_lesson=L
local R,S=GSA.bus_reference_sweep,GSA.science
local h=math.sqrt(.5)
local target='bus_stop_port_02'
local sensor='camera-360-left'
local direction={0,0,-h,h}
local function norm(v) return math.sqrt(v[1]^2+v[2]^2+v[3]^2) end
local function clear() return false end
local cache=nil

local function simulated_sweep(location,heading,t,bias)
    local physical={time_s=t,position_enu_m=location,
        body_to_map_xyzw=heading,velocity_enu_mps={0,0,0}}
    local estimate={position_enu_m=S.add(physical.position_enu_m,bias),body_to_map_xyzw=heading}
    local environment={}
    for _,suffix in ipairs({'front','right','back','left','up','down'}) do
        environment['camera-360-'..suffix]={sun_angle_rad=math.pi/2,
            base_clipping_fraction=.02,lens_obstruction_fraction=0}
    end
    return assert(R.observe_at_calendar('car',physical,estimate,36000,clear,environment))
end

local function recorded_sweep(delta,t,bias)
    return simulated_sweep({500900,7401070+delta,100},direction,t,bias)
end

local function selected_solution(a,b)
    local faces={'first/'..sensor,'second/'..sensor}
    return GSA.bus_inventory.reconstruct_reference_pair({
        {id='first',observation=a},{id='second',observation=b},
    },faces,faces[1],faces[2],target)
end

function L.examples()
    if not cache then
        local zero={0,0,0}
        local a=recorded_sweep(0,.2,zero)
        local _,same=selected_solution(a,recorded_sweep(0,.4,zero))
        local _,shallow=selected_solution(a,recorded_sweep(.3,.5,zero))
        assert(same=='coincident_views' and shallow=='insufficient_parallax')
        local ordinary=assert(selected_solution(a,recorded_sweep(4,.6,zero)))
        local bump={1,-.75,.3}
        local biased=assert(selected_solution(recorded_sweep(0,.2,bump),recorded_sweep(4,.6,bump)))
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

-- Synthetic shared worksheet: a larger qualifying angle does not guarantee
-- lower independent error. Held-out truth is used only after triangulation.
function L.range_replay()
    local truth={0,0,0}
    local shots={
        {id='A',range_m=10,bearing_deg=-3,pointing_perturbation_deg=.1},
        {id='B',range_m=10,bearing_deg=3,pointing_perturbation_deg=-.1},
        {id='C',range_m=100,bearing_deg=12,pointing_perturbation_deg=-.1},
    }
    local rays={}
    for _,shot in ipairs(shots) do
        local a=math.rad(shot.bearing_deg)
        local b=math.rad(shot.bearing_deg+shot.pointing_perturbation_deg)
        rays[shot.id]={origin={shot.range_m*math.sin(a),-shot.range_m*math.cos(a),0},
            direction={-math.sin(b),math.cos(b),0}}
    end
    local rows={}
    for _,ids in ipairs({{'A','B'},{'A','C'},{'B','C'}}) do
        local result=assert(GSA.camera.triangulate(rays[ids[1]],rays[ids[2]],250))
        rows[#rows+1]={ids=ids,acute_angle_deg=math.deg(result.convergence_rad),
            estimated_enu_m=result.enu_m,ray_separation_m=result.ray_separation_m,
            held_out_error_m=norm(S.sub(result.enu_m,truth))}
    end
    return {truth_enu_m=truth,shots=shots,rows=rows}
end

function L.range_examples()
    local lines={'Synthetic target at (0,0,0) ENU. A and B: 10 m from truth; C: 100 m.',
        'Each ray has 0.1° pointing error. All three pairs pass the shared 5° acute-angle, forward and 250 m geometry bounds.'}
    for _,row in ipairs(L.range_replay().rows) do
        lines[#lines+1]=string.format('%s + %s: %.1f° angle; %.3f m separation; %.3f m held-out error.',
            row.ids[1],row.ids[2],row.acute_angle_deg,row.ray_separation_m,row.held_out_error_m)
    end
    lines[#lines+1]='A wider angle and zero separation can still give a worse position. Check independent truth; no new pair ranking or mission gate.'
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


-- Independent educational witness: selected valid images are not 3D stop coverage.
-- Route geometry is used only to stage the simulation, never to solve a stop.
function L.stop_replay(omit_last_view)
    local lane,I=GSA.bus_lane,GSA.bus_inventory
    local stops=lane.reference_stops()
    local sweeps,selected,requests={}, {}, {}
    for i,stop in ipairs(stops) do
        local spot=stop.center_enu_m
        local port=stop.region=='port'
        local heading=port and direction or {0,0,0,1}
        local x,y=port and 500900 or spot[1],port and spot[2] or 7400900
        local a,b=stop.id..'-first',stop.id..'-second'
        sweeps[#sweeps+1]={id=a,observation=simulated_sweep({x,y,100},heading,i*2,{0,0,0})}
        sweeps[#sweeps+1]={id=b,observation=simulated_sweep({
            x+(port and 0 or 4),y+(port and 4 or 0),100},heading,i*2+1,{0,0,0})}
        local f,s=a..'/'..sensor,b..'/'..sensor
        selected[#selected+1]=f
        if i<#stops or not omit_last_view then selected[#selected+1]=s end
        requests[#requests+1]={id=stop.id,first=f,second=s}
    end
    local image_scope=assert(I.scope_reference(sweeps,selected))
    local rows,reconstructed={},0
    for _,request in ipairs(requests) do
        local result,reason=I.reconstruct_reference_pair(sweeps,selected,
            request.first,request.second,request.id)
        if result then reconstructed=reconstructed+1 end
        rows[#rows+1]={id=request.id,result=result,reason=reason}
    end
    return {image_scope=image_scope,rows=rows,reconstructed_count=reconstructed}
end

local stop_lines
function L.stop_examples()
    if not stop_lines then
        local full,short=L.stop_replay(false),L.stop_replay(true)
        local function summary(title,run)
            return string.format('%s: %d/%d selected photos valid; %d/%d stops reconstructed.',
                title,run.image_scope.valid_face_count,#run.image_scope.fraction_face_ids,
                run.reconstructed_count,#run.rows)
        end
        stop_lines={
            summary('Two views per stop',full),
            summary('Leave out one Waterfront 03 view',short),
            'All the selected photos are still valid. Recollect a second view of Waterfront 03.',
        }
    end
    return {stop_lines[1],stop_lines[2],stop_lines[3]}
end
