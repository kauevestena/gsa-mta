-- In-game pilot: optional private radar guide, no movement changes, images,
-- persistent campaign changes, navigation estimate or delivery.
local A,M,Signals=GSA.bus_lane_adapter,GSA.bus_wagon_motion,GSA.bus_signal_lesson
local Rays=GSA.bus_reconstruction_lesson
local Readiness=GSA.bus_capture_readiness
local plans,marked_vehicles,timed_vehicles={},{},{}
local target_vehicles,target_elements={},{}
local guide_vehicles={}
local cmd='gsabuslane'
-- Follow the two defined legs from the far Port end through the bend,
-- then out along Waterfront. This is an optional training itinerary.
local guide_stations={'port-03','port-02','port-01','corner','waterfront-01','waterfront-02','waterfront-03'}
local guide_radius_m=4
-- Bounded temporary training history only, not the original physical buffer.
local practice_sweep_limit=24

local function tell(player,message) outputChatBox('[GSA Bus Lane] '..message,player,180,230,255) end
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function is_driver(player)
    local vehicle=GSA.story_vehicles.riddenBy(player,'car')
    if not vehicle or getPedOccupiedVehicle(player)~=vehicle or getPedOccupiedVehicleSeat(player)~=0 then return nil end
    return vehicle
end
local function position(vehicle) return {getElementPosition(vehicle)} end
local function day_and_time(seconds)
    local minutes=math.floor(seconds/60)
    return string.format('day %d at %02d:%02d',math.floor(minutes/1440)+1,math.floor(minutes/60)%24,minutes%60)
end
local function original_layout(player,label)
    if label~=nil and label~='port' and label~='waterfront' then
        tell(player,'Use /'..cmd..' layout [port|waterfront].')
        return
    end
    local source=GSA.bus_lane.reference_layout()
    tell(player,string.format('Original fictional ENU: two 230 m legs; %.2f m lane width. These positions do not place roads, signs, or survey marks in MTA.',
        2*source.lane_half_width_m))
    if label==nil then
        tell(player,'Port runs south to the corner. Waterfront runs east. Blue signs sit 6 m off their centerlines, not inside the lane.')
        tell(player,'Use /'..cmd..' layout port or layout waterfront to read coordinates. No vehicle required.')
        return
    end
    for _,leg in ipairs(source.legs) do
        if leg.id==label then
            tell(player,string.format('%s centerline E/N/U: (%d, %d, %d) to (%d, %d, %d) m.',
                label,leg.start[1],leg.start[2],leg.start[3],leg.finish[1],leg.finish[2],leg.finish[3]))
        end
    end
    for _,sign in ipairs(source.stop_signs) do
        if sign.region==label then
            tell(player,string.format('%s sign center: E %d / N %d / U %d m. Roadside target, not a control or a lane position.',
                sign.id,sign.center_enu_m[1],sign.center_enu_m[2],sign.center_enu_m[3]))
        end
    end
end

-- Read-only numerical lesson: the ordinary capture lane cannot be
-- substituted for original city upload locations. No plan or vehicle needed.
local function original_upload_lesson(player,language,extra)
    local messages={
        en={title='Original fictional Old Center upload anchors (ENU metres):',
            names={office_entry='Office entrance',unload_point='Southern unload',unload_point_north='Northern unload',wifi_zone_office='Office Wi-Fi'},
            distance='Nearest anchor to the Bus Corridor corner: %.2f m horizontally. The Port/Waterfront lane is not an original upload point.',
            edge='At the northern unload: 10.000 m passes, 10.001 m fails; height does not change the horizontal test.',
            caution='The practice corner is hypothetical. This lesson places no native marker, captures no data and issues no earned upload or credit.'},
        pt={title='Pontos originais fictícios de descarga no Centro Antigo (ENU em metros):',
            names={office_entry='Entrada do escritório',unload_point='Descarga sul',unload_point_north='Descarga norte',wifi_zone_office='Wi-Fi do escritório'},
            distance='Ponto mais próximo da esquina do Corredor de Ônibus: %.2f m na horizontal. A faixa do Porto/Orla não é um ponto de descarga original.',
            edge='Na descarga norte: 10,000 m passa, 10,001 m falha; a altura não altera o teste horizontal.',
            caution='A esquina de prática é hipotética. Esta lição não cria marcador nativo, não coleta dados nem concede descarga ou crédito.'},
    }
    local words=messages[language or 'en']
    if not words or extra~=nil then tell(player,'Use /'..cmd..' unload [en|pt].');return end
    local offload=GSA.bus_photo_offload
    local anchors=offload.original_anchors()
    local corner=GSA.bus_lane.reference_layout().legs[1].finish
    local nearest=math.huge
    tell(player,words.title)
    for _,row in ipairs(anchors) do
        local e,n,u=row.position_enu[1],row.position_enu[2],row.position_enu[3]
        nearest=math.min(nearest,math.sqrt((e-corner[1])^2+(n-corner[2])^2))
        tell(player,string.format('%s (%s): E %.0f / N %.0f / U %.1f m.',words.names[row.object_id],row.object_id,e,n,u))
    end
    tell(player,string.format(words.distance,nearest))
    tell(player,words.edge)
    tell(player,words.caution)
end

local function deadline_preview(player,label)
    local hour,minute
    if label==nil then
        hour,minute=getTime()
    elseif type(label)=='string' then
        hour,minute=label:match('^(%d%d):(%d%d)$')
        hour,minute=tonumber(hour),tonumber(minute)
    end
    if not finite(hour) or not finite(minute) or hour%1~=0 or minute%1~=0 or hour<0 or hour>23 or minute<0 or minute>59 then
        tell(player,'Use /'..cmd..' deadline HH:MM (24-hour clock), or omit the time to preview now.')
        return
    end
    local accept_s=hour*3600+minute*60
    local plan=GSA.bus_lane.delivery_clock_plan(accept_s)
    tell(player,string.format('Practice only. If accepted %s: recommended by %s (30 h); expires after %s (36 h).',
        day_and_time(accept_s),day_and_time(plan.due_s),day_and_time(plan.expires_s)))
    local next_note=''
    if plan.following_s==plan.expires_s then
        next_note=' (last eligible instant; the contract is late)'
    elseif plan.following_status=='expired' then
        next_note=' (after expiry)'
    elseif plan.following_status=='late' then
        next_note=' (late)'
    end
    tell(player,string.format('First available lane time: %s. Next opening: %s%s. No mission started.',
        day_and_time(plan.first_s),day_and_time(plan.following_s),next_note))
end
local function clear_marker(plan)
    if plan and isElement(plan.marker) then destroyElement(plan.marker) end
    if plan then
        if marked_vehicles[plan.vehicle]==plan then marked_vehicles[plan.vehicle]=nil end
        plan.marker=nil
    end
end
local function stop_timed(plan)
    if not plan or not plan.timed then return end
    local timer=plan.timed.timer
    plan.timed=nil
    if timed_vehicles[plan.vehicle]==plan then timed_vehicles[plan.vehicle]=nil end
    if timer and isTimer(timer) then killTimer(timer) end
end
local function clear_targets(plan)
    if not plan or not plan.targets then return end
    local targets=plan.targets
    plan.targets=nil
    if target_vehicles[plan.vehicle]==plan then target_vehicles[plan.vehicle]=nil end
    for _,marker in ipairs(targets) do target_elements[marker]=nil end
    for _,marker in ipairs(targets) do
        if isElement(marker) then destroyElement(marker) end
    end
end
local function stop_guide_auto(plan)
    if not plan or not plan.guide_auto then return end
    local timer=plan.guide_auto.timer
    plan.guide_auto=nil
    if guide_vehicles[plan.vehicle]==plan then guide_vehicles[plan.vehicle]=nil end
    if timer and isTimer(timer) then killTimer(timer) end
end
local function clear_plan(player)
    stop_guide_auto(plans[player])
    clear_targets(plans[player])
    stop_timed(plans[player])
    clear_marker(plans[player])
    plans[player]=nil
end
local function set_marker(player,plan,label,world)
    world=world or A.waypoint_world(plan.frame,label)
    if not world then
        tell(player,'Use /'..cmd..' marker port-01 to port-03, waterfront-01 to waterfront-03, or clear.')
        return
    end
    -- Provide the requesting player as visibleTo at creation. No
    -- broadcast blip or collision object exists, even transiently.
    local next_marker=createBlip(world[1],world[2],world[3],0,2,95,215,235,255,0,350,player)
    if not next_marker or not setElementDimension(next_marker,plan.dimension) then
        if isElement(next_marker) then destroyElement(next_marker) end
        tell(player,'The practice radar marker is unavailable; no route or capture is set.')
        return
    end
    clear_marker(plan)
    plan.marker=next_marker
    marked_vehicles[plan.vehicle]=plan
    if label=='corner' then
        tell(player,'Corner: private practice radar dot where the two modeled legs meet.')
    else
        tell(player,label..': private practice radar dot opposite the modeled sign. Follow safe ground; this is not a mapped San Andreas road or survey capture.')
    end
    return true
end

-- Private visual practice targets at the actual projected sign centres.
-- Coronas are guidance only: no marker-hit handling, sign detection,
-- native visibility proof, capture, acceptance or campaign evidence.
local function show_targets(player,plan,action)
    if action==nil or action=='status' then
        tell(player,plan.targets and 'Six private modeled sign-centre targets are shown.' or 'Modeled sign-centre targets are hidden.')
        return
    end
    if action~='show' then tell(player,'Use /'..cmd..' targets show, targets status or targets clear.'); return end
    if plan.targets then tell(player,'Six modeled sign-centre targets are already shown.'); return end
    if target_vehicles[plan.vehicle] then tell(player,'This wagon already has private targets.'); return end
    local targets={}
    plan.targets=targets
    target_vehicles[plan.vehicle]=plan
    for _,id in ipairs(GSA.bus_lane.required_stop_ids()) do
        local label=id:gsub('^bus_stop_',''):gsub('_','-')
        local world=A.stop_world(plan.frame,label)
        local marker=world and createMarker(world[1],world[2],world[3],'corona',0.8,95,215,235,180,player)
        if not isElement(marker) or plans[player]~=plan or plan.targets~=targets
            or getPlayerAccount(player)~=plan.account then
            if isElement(marker) then destroyElement(marker) end
            clear_targets(plan)
            if isElement(player) and getPlayerAccount(player)==plan.account then
                tell(player,'Modeled target markers unavailable; no partial target set kept.')
            end
            return
        end
        targets[#targets+1]=marker
        target_elements[marker]=plan
        if not setElementDimension(marker,plan.dimension) or not isElement(marker)
            or plans[player]~=plan or plan.targets~=targets or getPlayerAccount(player)~=plan.account
            or is_driver(player)~=plan.vehicle then
            clear_targets(plan)
            if isElement(player) and getPlayerAccount(player)==plan.account then
                tell(player,'Modeled target markers unavailable; no partial target set kept.')
            end
            return
        end
    end
    tell(player,'Six private modeled sign-centre targets shown, 6 m off the lane and 2 m above its authored level. Follow safe ground; no real stops, photos or credit.')
end

local function guide_world(plan,step)
    local label=guide_stations[step]
    if label=='corner' then return plan.frame.origin end
    return A.waypoint_world(plan.frame,label)
end

local function show_guide(player,plan,vehicle,action)
    if action=='clear' then
        stop_guide_auto(plan)
        if plan.guide_step then clear_marker(plan) end
        plan.guide_step=nil
        tell(player,'Guided practice cleared.')
        return
    end
    local step=plan.guide_step
    if action=='start' then
        if step then tell(player,'Use /'..cmd..' guide clear before restarting.'); return end
        if not set_marker(player,plan,guide_stations[1],guide_world(plan,1)) then return end
        step=1
        plan.guide_step=step
        tell(player,'Rehearse from the far Port end through the corner toward Waterfront. These are practice stations, not survey observations.')
    elseif action~=nil and action~='next' then
        tell(player,'Use /'..cmd..' guide start, guide next, guide auto, guide pause or guide clear.')
        return
    end
    if not step then tell(player,'Use /'..cmd..' guide start to begin the practice route.'); return end
    local target=guide_world(plan,step)
    local current=position(vehicle)
    local hour,minute=getTime()
    local view=A.read(plan.frame,current,hour,minute)
    if not view or not target then tell(player,'The rehearsal position or clock is unavailable.'); return end
    local dx,dy=target[1]-current[1],target[2]-current[2]
    local distance=math.sqrt(dx*dx+dy*dy)
    if action=='next' then
        if not view.window_open then
            tell(player,'Wait for the practice lane to reopen at 10:00; it closes at 16:00.')
            return
        end
        if not view.in_lane or distance>guide_radius_m then
            tell(player,string.format('Stay in the modeled lane and come within %d m of %s first (now %.1f m).',
                guide_radius_m,guide_stations[step],distance))
            return
        end
        if step==#guide_stations then
            stop_guide_auto(plan)
            clear_marker(plan)
            plan.guide_step=nil
            tell(player,'Guided practice complete: six stops and the corner. No survey observations, campaign progress or rewards recorded.')
            return
        end
        if not set_marker(player,plan,guide_stations[step+1],guide_world(plan,step+1)) then return end
        step=step+1
        plan.guide_step=step
        target=guide_world(plan,step)
        dx,dy=target[1]-current[1],target[2]-current[2]
        distance=math.sqrt(dx*dx+dy*dy)
    elseif not isElement(plan.marker) then
        if not set_marker(player,plan,guide_stations[step],target) then return end
    end
    tell(player,string.format('Practice point %d/%d: %s, %.1f m away. Lane window %s. Use /%s guide next at the dot.',
        step,#guide_stations,guide_stations[step],distance,view.window_open and 'open' or 'closed',cmd))
end
-- A real driving convenience for the existing optional route: one current
-- station at a time, no simulated completion, camera sample or reward.
local function guide_auto(player,plan,vehicle,action)
    if action=='pause' then
        stop_guide_auto(plan)
        tell(player,'Automatic guide paused; use guide next or guide auto to continue.')
        return
    end
    if not plan.guide_step then tell(player,'Use /'..cmd..' guide start before guide auto.');return end
    if plan.guide_auto then tell(player,'Automatic guide is already running.');return end
    if guide_vehicles[vehicle] then tell(player,'This wagon already has an automatic guide.');return end
    if isPedDead(player) then tell(player,'Use your living driver to continue the practice.');return end
    local target=guide_world(plan,plan.guide_step)
    if not isElement(plan.marker) and not set_marker(player,plan,guide_stations[plan.guide_step],target) then return end
    local session={}
    plan.guide_auto=session
    local timer=setTimer(function()
        if plans[player]~=plan or plan.guide_auto~=session then return end
        if not isElement(player) or getPlayerAccount(player)~=plan.account
            or isPedDead(player) or is_driver(player)~=vehicle
            or getElementDimension(vehicle)~=plan.dimension or getElementDimension(player)~=plan.dimension
            or getElementInterior(vehicle)~=0 or getElementInterior(player)~=0 then
            stop_guide_auto(plan);clear_marker(plan);return
        end
        if not plan.guide_step or not isElement(plan.marker) then stop_guide_auto(plan);return end
        local current=position(vehicle)
        local hour,minute=getTime()
        local view=A.read(plan.frame,current,hour,minute)
        local goal=guide_world(plan,plan.guide_step)
        if not view or not view.location_and_time_pass or not goal then return end
        local dx,dy=goal[1]-current[1],goal[2]-current[2]
        if dx*dx+dy*dy>guide_radius_m*guide_radius_m then return end
        -- A callback can advance only the current station. Never skip
        -- observations during delayed timers or claim travelled coverage.
        if getPlayerAccount(player)~=plan.account or is_driver(player)~=vehicle then
            stop_guide_auto(plan);clear_marker(plan);return
        end
        show_guide(player,plan,vehicle,'next')
    end,500,0)
    if not timer then plan.guide_auto=nil;tell(player,'Automatic guide timer unavailable. Use guide next.');return end
    session.timer=timer
    guide_vehicles[vehicle]=plan
    tell(player,'Automatic guide running: the next private radar dot appears when you reach the current station inside the open lane. No survey credit.')
end
local function show(player,plan,vehicle)
    local hour,minute=getTime()
    local view=A.read(plan.frame,position(vehicle),hour,minute)
    if not view then tell(player,'This position or in-game clock reading is unavailable.'); return end
    tell(player,string.format('%02d:%02d · %s the modeled lane · survey window %s (10:00 to before 16:00).',
        hour,minute,view.in_lane and 'inside' or 'outside',view.window_open and 'open' or 'closed'))
    tell(player,string.format('From the corner: %.1f m east / %.1f m north. Lane and clock check only; no images or credit.',
        view.east_m,view.north_m))
end
-- Only location/time and wagon ownership are read from the actual practice.
-- The other inputs are explicitly prepared examples, never observed navigation,
-- actual battery, autonomy or storage. No capture or state change is performed.
local function capture_readiness(player,plan,vehicle,label)
    local hour,minute=getTime()
    local world=position(vehicle)
    local view=A.read(plan.frame,world,hour,minute)
    if not view then tell(player,'The practice position or clock is unavailable.'); return end
    if label==nil then
        tell(player,string.format('Owned wagon · modeled lane %s · window %s. Actual capture readiness is unavailable: no observed navigation, Gimbalina, autonomy or storage evidence.',
            view.in_lane and 'inside' or 'outside',view.window_open and 'open' or 'closed'))
        tell(player,'Try readiness nominal, no-nav, fled, no-power or five-free for a prepared example at this position and time. No capture or credit.')
        return
    end
    local scenarios={nominal={true,false,60,1594},['no-nav']={false,false,60,1594},
        fled={true,true,60,1594},['no-power']={true,false,0,1594},['five-free']={true,false,60,1595}}
    local example=scenarios[label]
    if not example then tell(player,'Use readiness nominal, no-nav, fled, no-power or five-free.'); return end
    local point=A.to_reference(plan.frame,world)
    local _,reason=Readiness.check({platform='car',position_enu=point,
        second_of_day=hour*3600+minute*60,observed_navigation=example[1],gimbalina_fled=example[2],
        remaining_autonomy_s=example[3],used_storage_units=example[4]})
    local advice={ready='six storage units fit; preflight would pass',survey_window_closed='survey window closed (10:00 to before 16:00)',
        use_bus_lane='outside the modeled lane',wait_navigation='wait for observed navigation',
        gimbalina_fled='Gimbalina fled; recover her before capture',autonomy_exhausted='autonomy exhausted',
        virtual_storage_full='only five storage units free; six required',requires_platform='requires a mounted car or better'}
    tell(player,string.format('Prepared %s example: navigation %s, Gimbalina %s, autonomy %d s, %d/1600 storage units used.',
        label,example[1] and 'available' or 'missing',example[2] and 'fled' or 'present',example[3],example[4]))
    tell(player,'Preflight result: '..(advice[reason] or 'invalid preparation')..'. No actual navigation, capture, storage change or campaign credit.')
end
-- Use the actual modeled wagon pose/motion, but deliberately prepared
-- lighting/lens conditions. No image, privacy or native line-of-sight evidence.
local function quality_preview(player,motion,sec,label,quiet,physical_time_s)
    local environments={
        clean={math.pi/3,0.02,0},
        glare={0,0.02,0},
        blocked={math.pi/3,0.02,0.25},
    }
    local example=environments[label or 'clean']
    if not example then tell(player,'Use quality clean, glare or blocked.'); return end
    local per_face={}
    for _,suffix in ipairs({'front','right','back','left','up','down'}) do
        per_face['camera-360-'..suffix]={sun_angle_rad=example[1],base_clipping_fraction=example[2],
            lens_obstruction_fraction=example[3]}
    end
    local observation=GSA.bus_reference_sweep.preview_quality_reference(motion,sec,per_face,physical_time_s)
    if not observation then
        if not quiet then tell(player,'The reference panorama quality could not be evaluated.') end
        return
    end
    if quiet then return observation end
    tell(player,string.format('Prepared %s conditions on all six faces: sun angle %.0f degrees, base clipping %.0f%%, lens obstruction %.0f%%.',
        label or 'clean',math.deg(example[1]),100*example[2],100*example[3]))
    local selected={}
    for _,face in ipairs(observation.faces) do
        selected[#selected+1]='practice/'..face.sensor_id
        if #face.features>0 then
            local q=face.technical_quality
            local problems={}
            if q.motion_blur_exceeded then problems[#problems+1]='blur' end
            if q.clipping_exceeded then problems[#problems+1]='clipping' end
            if q.lens_obstruction_exceeded then problems[#problems+1]='lens obstruction' end
            tell(player,string.format('%s: %d stop(s), %.2f px blur, %.0f%% clipping, %.0f%% obstruction; %s.',
                face.sensor_id:gsub('^camera%-360%-',''),#face.features,face.motion_blur_px,
                100*q.clipping_fraction,100*q.lens_obstruction_fraction,
                q.passed and 'technical pass' or table.concat(problems,', ')))
        end
    end
    local scope=GSA.bus_inventory.scope_reference({{id='practice',observation=observation}},selected)
    if scope then
        tell(player,string.format('One modeled sweep: %d/%d stop-bearing faces technically valid; %d selected faces total.',
            scope.valid_face_count,#scope.fraction_face_ids,#scope.full_selected_sweep_ids))
    end
    tell(player,'Prepared lighting and clear-scene geometry only. No observed obstructions, images, privacy, delivery or campaign credit.')
    return observation
end

-- A deliberately temporary log of reference sweeps, driven by distinct
-- player-requested modeled shutter events. Retakes remain distinct IDs,
-- and even failed or non-stop faces stay in the selected sweep.
-- Choose a pair from the player's own bounded reference log, not the
-- prepared worked examples. No inferred world-truth coordinates or new
-- capture, protected receipt, confirmed target, or Office job is created.
local function review_pair(player,sweeps,selected,stop,first,second)
    local target
    for _,id in ipairs(GSA.bus_lane.required_stop_ids()) do
        if stop==id:gsub('^bus_stop_',''):gsub('_','-') then target=id; break end
    end
    if not target or type(first)~='string' or type(second)~='string' then
        tell(player,'Use review pair <port-01 to port-03|waterfront-01 to waterfront-03> <face ID> <face ID>. Copy IDs from review geometry.')
        return
    end
    local a,b=first:match('^([^/]+)/'),second:match('^([^/]+)/')
    if a and b and a==b then
        tell(player,'Choose faces from two distinct modeled shutter events. A second face at one shutter is not a second vehicle viewpoint.')
        return
    end
    local result,reason=GSA.bus_inventory.reconstruct_reference_pair(sweeps,selected,first,second,target)
    if not result then
        local message=({
            coincident_views='The modeled camera positions coincide. Move along the lane and reframe.',
            insufficient_parallax='The smaller crossing angle is below 5°. Move and obtain another separated view.',
            behind_ray='The closest intersection lies behind a camera. Reframe both views toward the sign.',
            reference_ray_range_exceeded='At least one closest-point ray distance exceeds the original 250 m limit.',
            reference_capture_quality_rejected='A chosen modeled face failed capture quality. Select an eligible face.',
            reference_target_not_observed='A chosen face does not observe this modeled stop.',
            unknown_reference_face='A chosen face ID is not in the temporary log. Use review geometry.',
            reference_face_not_selected='A chosen face ID is not in the temporary log selection. Use review geometry.',
        })[reason] or 'This reference pair cannot be solved.'
        tell(player,'Modeled pair not resolved: '..message)
        return
    end
    local p=result.enu_m
    tell(player,string.format('%s modeled estimate: E %.2f m / N %.2f m / U %.2f m in original reference ENU.',
        stop,p[1],p[2],p[3]))
    tell(player,string.format('Acute convergence %.2f°; closest ray separation %.3f m. Both forward rays meet the 250 m bound.',
        math.deg(result.convergence_rad),result.ray_separation_m))
    tell(player,'Ray separation is not independent accuracy. No confirmed feature, Office approval, saved product or Coords.')
end

-- Preview one detached packet from the player's own temporary modeled
-- shutters. The ordinal is a practice identifier, not an allocated camera
-- sequence. Ideal reference pose is never observed GNSS/IMU evidence.
local function prepared_attempt(sweep)
    local obs=sweep.observation
    local attempts={}
    for _,face in ipairs(obs.faces) do
        local id=face.sensor_id:gsub('^camera%-360%-','')
        local features={}
        for _,f in ipairs(face.features) do features[#features+1]=f.target_id end
        attempts[id]={sequence_exhausted=false,pending_queue_count=0,
            quality_passed=face.technical_quality.passed,feature_ids=features}
    end
    -- This is the prepared all-schedulers-ready branch, not a claim that
    -- navigation, storage or a real shutter scheduler has passed preflight.
    local outcomes=GSA.bus_sweep_outcomes.reduce(0,attempts)
    if not outcomes then return nil end
    return {source=obs.source,second_of_day=obs.second_of_day,
        estimated_body_pose=obs.estimated_body_pose,faces=obs.faces,outcomes=outcomes}
end

local function prepare_packet(sweep,n)
    local attempt=prepared_attempt(sweep)
    if not attempt then return nil end
    local sequences={}
    for _,face in ipairs(attempt.faces) do
        sequences[face.sensor_id:gsub('^camera%-360%-','')]=n
    end
    local rows=GSA.bus_reference_packet.prepare(attempt,attempt.second_of_day,sequences)
    if not rows or #rows~=6 then return nil end
    return rows
end

local function review_packet(player,sweeps,index)
    if type(index)~='string' or not index:match('^%d+$') then
        tell(player,'Use review packet <sweep number from the temporary log>.'); return
    end
    local n=tonumber(index)
    local sweep=n and sweeps[n]
    if not sweep then tell(player,'That modeled sweep is not in the temporary log.'); return end
    local obs=sweep.observation
    local attempt=prepared_attempt(sweep)
    local packet=attempt and GSA.bus_reference_packet.preview(attempt,obs.second_of_day,n)
    if not packet or packet.face_count~=6 then tell(player,'Modeled packet could not be prepared.');return end
    local passing,feature_faces,details=0,0,{}
    for _,face in ipairs(packet.faces) do
        if face.quality_pass then passing=passing+1 end
        if face.feature_count>0 then feature_faces=feature_faces+1 end
        details[#details+1]=string.format('%s: %s, %d stops',face.sensor_id:gsub('^camera%-360%-',''),
            face.quality_pass and 'pass' or 'fail',face.feature_count)
    end
    local clock=obs.second_of_day
    tell(player,string.format('Prepared modeled sweep %d: %d/6 technically passing faces; %d/6 stop-bearing faces.',
        n,passing,feature_faces))
    tell(player,table.concat(details,'; ',1,3))
    tell(player,table.concat(details,'; ',4,6))
    tell(player,string.format('Six RGB8 thumbnails, 256x144 each, %d raw bytes; %d base64 bytes.',
        packet.raw_rgb_bytes,packet.encoded_rgb_bytes))
    tell(player,string.format('Acquisition game time %02d:%02d. Base64 size excludes other packet metadata.',math.floor(clock/3600),math.floor(clock/60)%60))
    if sweep.timed then
        tell(player,string.format('Physical elapsed time in that practice session: %.3f s; game clock is separate.',obs.estimated_body_pose.time_s))
    else
        tell(player,'Manual isolated framing uses a zero-relative physical epoch.')
    end
    tell(player,'Ideal modeled pose and prepared sequence IDs, not observed navigation or native photos. No upload, protection, privacy approval or credit.')
end

-- Practice-only detached batch at a hypothetical upload point placed at
-- the modeled corner. Do not call the store or fabricate a custody receipt.
local function review_batch(player,plan,sweeps,first,second)
    local function ordinal(v)
        return type(v)=='string' and v:match('^%d+$') and tonumber(v) or nil
    end
    local a,b=ordinal(first),ordinal(second)
    if not a or not sweeps[a] or (second~=nil and (not b or not sweeps[b] or b<=a)) then
        tell(player,'Use review batch <sweep> [later sweep] from the temporary log. At most two sweeps.');return
    end
    local ref=A.to_reference(plan.frame,position(plan.vehicle))
    local anchor={{object_class='wifi_hotspot',object_id='practice_corner',position_enu={500900,7400900,100}}}
    if not GSA.bus_photo_offload.near(ref,anchor) then
        tell(player,'Return within 10 m horizontally of the modeled corner for the hypothetical upload rehearsal.');return
    end
    local hour,minute=getTime()
    if not A.read(plan.frame,position(plan.vehicle),hour,minute) then tell(player,'Practice clock unavailable.');return end
    local photos,ids={},{}
    for _,n in ipairs(b and {a,b} or {a}) do
        local rows=prepare_packet(sweeps[n],n)
        if not rows then tell(player,'Modeled packet could not be prepared.');return end
        for _,row in ipairs(rows) do photos[#photos+1]=row;ids[#ids+1]=row.sample_id end
    end
    local state={position_enu=ref,anchors=anchor,active_contract=true,pending_sample_ids=ids,protected_sample_ids={},
        state_after_clock='Coletando',storage_units_used=#ids,remaining_autonomy_s=0,gimbalina_fled=false,gimbalina_has_fled_to_safety=false}
    local prepared=GSA.bus_photo_batch.prepare(state,{batch_id='practice-'..a..'-'..(b or a),contract_id='HIST-05',
        calendar_receipt_s=hour*3600+minute*60,pending_photos=photos})
    if not prepared then tell(player,'Hypothetical modeled batch could not be prepared.');return end
    tell(player,string.format('Detached practice batch: %d photos, %d serialized bytes, %d hypothetical storage units.',#photos,#prepared.bytes,#ids))
    local review=GSA.bus_photo_office_scope.from_detached(prepared)
    if not review then tell(player,'Detached selection review unavailable.');return end
    local kept,pruned=review.keep_all,review.pruned
    local function fraction(label,scope)
        tell(player,string.format('%s: %d selected; %d/%d stop-bearing faces technically valid (%.2f%%).',
            label,#scope.full_selected_sweep_ids,scope.valid_face_count,#scope.fraction_face_ids,
            100*scope.valid_image_fraction))
    end
    fraction('Detached keep all',kept)
    fraction('Detached prune rejected',pruned)
    if not pruned.prune_applied then tell(player,'All rejected: the original selection retains the full failed batch.') end
    local solved=0
    for _,row in ipairs(review.geometry) do
        if row.estimate_enu_m then
            solved=solved+1
            local p=row.estimate_enu_m
            tell(player,string.format('%s detached estimate: E %.2f m / N %.2f m / U %.2f m; acute convergence %.2f°; ray separation %.3f m.',
                row.target_id,p[1],p[2],p[3],math.deg(row.convergence_rad),row.ray_separation_m))
            tell(player,'Decoded selected samples: '..table.concat(row.sample_ids,' + '))
        end
    end
    tell(player,string.format('Detached selected geometry: %d/6 stops have an example pair of modeled forward rays within 250 m.',solved))
    tell(player,'This is modeled reconstruction and intermediate fraction only, not independent accuracy, privacy or Office approval.')
    tell(player,'Prepared active-contract and WiFi example only. The original 10 m horizontal upload rule passes; no real contract, upload, protected receipt, cleared buffer, autonomy change or credit.')
    tell(player,'Hypothetical corner only. /'..cmd..' unload shows the four actual original fictional unload locations.')
end

local function review_sweeps(player,plan,action,stop,first,second)
    if action=='clear' then
        stop_timed(plan)
        plan.practice_sweeps=nil
        tell(player,'Temporary sweep log cleared; modeled lane, marker and remembered framing unchanged.')
        return
    elseif action~=nil and action~='geometry' and action~='prune' and action~='pair' and action~='packet' and action~='batch' then
        tell(player,'Use review, review geometry, review prune, review pair, review packet, review batch or review clear.'); return
    end
    local sweeps=plan.practice_sweeps or {}
    if #sweeps==0 then tell(player,'No temporary modeled sweeps. Use record clean, glare or blocked inside the open lane.'); return end
    if action=='packet' then review_packet(player,sweeps,stop); return end
    if action=='batch' then
        if second~=nil then tell(player,'Use review batch <sweep> [later sweep]. At most two sweeps.'); return end
        review_batch(player,plan,sweeps,stop,first); return
    end
    local selected,seen,usable,samples={},{},{},{}
    for _,sweep in ipairs(sweeps) do
        for _,face in ipairs(sweep.observation.faces) do
            local id=sweep.id..'/'..face.sensor_id
            selected[#selected+1]=id
            samples[#samples+1]={sample_id=id,quality_pass=face.technical_quality.passed}
            for _,feature in ipairs(face.features) do
                seen[feature.target_id]=true
                if face.technical_quality.passed then usable[feature.target_id]=true end
            end
        end
    end
    if action=='pair' then review_pair(player,sweeps,selected,stop,first,second); return end
    if action=='prune' then
        local keep,_,applied=GSA.bus_photo_office_selection.select_sample_ids(samples,true)
        local full=GSA.bus_inventory.scope_reference(sweeps,selected)
        local pruned=keep and GSA.bus_inventory.scope_reference(sweeps,keep)
        local rows=keep and GSA.bus_inventory.practice_geometry_summary(sweeps,keep)
        if not full or not pruned or not rows then tell(player,'Temporary selection evidence unavailable.'); return end
        local function fraction(label,review)
            tell(player,string.format('%s: %d selected modeled faces; %d/%d stop-bearing faces technically valid (%.2f%%).',
                label,#review.full_selected_sweep_ids,review.valid_face_count,#review.fraction_face_ids,
                100*review.valid_image_fraction))
        end
        fraction('Keep all',full)
        fraction('Preview prune rejected',pruned)
        if not applied then tell(player,'No passing modeled faces: original rule retains the full failed selection.') end
        local count=0
        for _,row in ipairs(rows) do if row.example_face_ids then count=count+1 end end
        tell(player,string.format('Pruned selection geometry: %d/6 stops with an eligible modeled pair. Removing rejected frames does not create another viewpoint.',count))
        tell(player,'Original temporary log unchanged. Selection preview only, not privacy, format, independent checks, Office approval or credit.')
        return
    end
    if action=='geometry' then
        local rows=GSA.bus_inventory.practice_geometry_summary(sweeps,selected)
        if not rows then tell(player,'Temporary geometry evidence unavailable.'); return end
        local count=0
        for _,row in ipairs(rows) do
            local name=row.id:gsub('^bus_stop_',''):gsub('_','-')
            if row.example_face_ids then
                count=count+1
                tell(player,string.format('%s: modeled pair %.2f° (%s, %s).',name,row.convergence_deg,
                    row.example_face_ids[1],row.example_face_ids[2]))
            elseif row.usable_shutters<2 then
                tell(player,string.format('%s: %d distinct usable modeled shutters; recollect another view.',name,row.usable_shutters))
            else
                tell(player,name..': no acceptable modeled pair despite multiple usable shutters; move and reframe.')
            end
        end
        tell(player,string.format('Reference pair geometry: %d/6 stops. Separate from the 90%% face fraction, independent check RMSE and Office approval. No confirmed features or credit.',count))
        return
    end
    local review=GSA.bus_inventory.scope_reference(sweeps,selected)
    if not review then tell(player,'Temporary sweep evidence unavailable.'); return end
    tell(player,string.format('Temporary log: %d/%d sweeps, %d unique selected faces. %d/%d stop-bearing faces technically valid (%.2f%%).',
        #sweeps,practice_sweep_limit,#review.full_selected_sweep_ids,review.valid_face_count,
        #review.fraction_face_ids,100*review.valid_image_fraction))
    local total,good,missing=0,0,{}
    for _,id in ipairs(GSA.bus_lane.required_stop_ids()) do
        if seen[id] then total=total+1 end
        if usable[id] then good=good+1
        else missing[#missing+1]=id:gsub('^bus_stop_',''):gsub('_','-') end
    end
    tell(player,string.format('Modeled signs seen: %d/6; seen in technically valid faces: %d/6.',total,good))
    if #missing>0 then tell(player,'Revisit for a technically valid face: '..table.concat(missing,', ')..'.') end
    tell(player,'Intermediate fraction only: '..(review.valid_image_fraction_passed and '90% threshold passes' or '90% threshold does not pass')..
        '. No reconstructed positions, check RMSE, privacy, format, mission approval or credit.')
end

local function record_sweep(player,plan,motion,sec,label,quiet,physical_time_s)
    local sweeps=plan.practice_sweeps or {}
    if #sweeps>=practice_sweep_limit then
        tell(player,'Temporary practice log is full (24 sweeps). Review or review clear; this is not vehicle storage.')
        return
    end
    local observation=quality_preview(player,motion,sec,label,quiet,physical_time_s)
    if not observation then return end
    sweeps[#sweeps+1]={id='practice-'..(#sweeps+1),observation=observation,timed=physical_time_s~=nil}
    plan.practice_sweeps=sweeps
    if not quiet then tell(player,string.format('Temporary modeled sweep %d/%d remembered. Use review. No images or vehicle storage.',#sweeps,practice_sweep_limit)) end
    return true
end

-- Bounded automatic *rehearsal* at the original 2 Hz target cadence.
-- Do not backfill delayed timer callbacks, synthesize navigation, or debit
-- actual storage. Neither game-clock advancement nor manual record is a tick.
local function timed_tick(player,plan,session)
    if plans[player]~=plan or plan.timed~=session then return end
    local function pause(reason)
        stop_timed(plan)
        if isElement(player) and getPlayerAccount(player)==plan.account then
            tell(player,'Timed practice stopped: '..reason..'. Review the temporary log; no capture or credit.')
        end
    end
    if not isElement(player) or getPlayerAccount(player)~=plan.account
        or isPedDead(player) or is_driver(player)~=plan.vehicle then pause('original driver or wagon unavailable'); return end
    local vehicle=plan.vehicle
    if getElementDimension(vehicle)~=plan.dimension or getElementDimension(player)~=plan.dimension
        or getElementInterior(vehicle)~=0 or getElementInterior(player)~=0 then
        pause('left the original outdoor dimension'); return
    end
    local now=getTickCount()
    if not finite(now) or now<plan.timed.last_ms then pause('physical clock unavailable or reset'); return end
    if now-plan.timed.last_ms<500 then return end
    local hour,minute=getTime()
    local view=A.read(plan.frame,position(vehicle),hour,minute)
    if not view or not view.location_and_time_pass then pause('outside open modeled lane'); return end
    local sec=hour*3600+minute*60
    local motion=M.read(plan.frame,getElementMatrix(vehicle,false),{getElementVelocity(vehicle)},sec)
    if not motion or getPlayerAccount(player)~=plan.account then pause('wagon motion unavailable'); return end
    if #(plan.practice_sweeps or {})>=practice_sweep_limit then pause('temporary log full'); return end
    plan.timed.last_ms=now
    if not record_sweep(player,plan,motion,sec,'clean',true,(now-plan.timed.started_ms)/1000) then pause('reference projection unavailable'); return end
    if #(plan.practice_sweeps or {})>=practice_sweep_limit then pause('temporary log full') end
end

local function timed_practice(player,plan,action)
    if action=='status' or action==nil then
        tell(player,string.format('Timed practice %s; %d/%d temporary modeled sweeps. No actual navigation, photos or credit.',
            plan.timed and 'running' or 'stopped',#(plan.practice_sweeps or {}),practice_sweep_limit))
        return
    end
    if action~='start' then tell(player,'Use /'..cmd..' timed start, timed status or timed stop.'); return end
    if plan.timed then tell(player,'Timed practice already running.'); return end
    if #(plan.practice_sweeps or {})>=practice_sweep_limit then
        tell(player,'Temporary practice log is full. Use review or review clear.'); return
    end
    local hour,minute=getTime()
    local view=A.read(plan.frame,position(plan.vehicle),hour,minute)
    local now=getTickCount()
    if isPedDead(player) or not view or not view.location_and_time_pass or not finite(now) then
        tell(player,'Start timed practice inside the open modeled lane with a valid physical clock.'); return
    end
    if timed_vehicles[plan.vehicle] then tell(player,'Another timed practice is using this wagon.'); return end
    local session={last_ms=now,started_ms=now}
    plan.timed=session
    local timer=setTimer(function() timed_tick(player,plan,session) end,500,0)
    if not timer then plan.timed=nil; tell(player,'Timed practice timer unavailable.'); return end
    plan.timed.timer=timer
    timed_vehicles[plan.vehicle]=plan
    tell(player,'Timed clean-scene rehearsal started: target 2 Hz (500 ms), missed callbacks not backfilled. No actual navigation or photos.')
end

local function show_framing(player,labels)
    if #labels==0 then tell(player,'No modeled bus stop is framed here.'); return end
    for _,item in ipairs(labels) do
        local name=item.target_id:gsub('^bus_stop_',''):gsub('_','-')
        local face=item.face_id:gsub('^camera%-360%-','')
        tell(player,string.format('%s · %s panorama face',name,face))
    end
end
local function stop_label(id)
    return (id:gsub('^bus_stop_',''):gsub('_','-'))
end
local pair_advice={
    insufficient_parallax='The smaller angle is under 5°. Move farther along the open lane and reframe this stop.',
    behind_ray='An angle was wide enough, but its intersection lay behind a camera. Reframe so both views point toward the sign.',
    coincident_views='The modeled ray origins coincide. Take the next view from a different position.',
    missing_usable_reference_rays='No usable modeled ray pair. Check that this stop is framed in both views.',
}
local function compare_framing(player,saved,view,labels,frame,world,rays,stored_pair)
    local east,north=view.east_m-saved.east_m,view.north_m-saved.north_m
    local separation=math.sqrt(east*east+north*north)
    tell(player,string.format('From the remembered framing: E %+.1f m / N %+.1f m; horizontal separation %.1f m.',
        east,north,separation))
    local reference,current={},{}
    for _,item in ipairs(saved.labels) do reference[item.target_id]=true end
    for _,item in ipairs(labels) do current[item.target_id]=true end
    local shared,remembered_only,current_only,missing={},{},{},{}
    for _,id in ipairs(GSA.bus_lane.required_stop_ids()) do
        local group
        if reference[id] and current[id] then group=shared
        elseif reference[id] then group=remembered_only
        elseif current[id] then group=current_only
        else group=missing end
        group[#group+1]=stop_label(id)
    end
    if #shared==0 then tell(player,'No modeled stop is visible in both framings.')
    else tell(player,'Modeled stops in both framings: '..table.concat(shared,', ')..'.') end
    if #remembered_only>0 then tell(player,'Only in remembered framing: '..table.concat(remembered_only,', ')..'.') end
    if #current_only>0 then
        tell(player,(stored_pair and 'Only in second framing: ' or 'Only in current framing: ')..table.concat(current_only,', ')..'.')
    end
    if #missing>0 then
        tell(player,'Not framed in either view: '..table.concat(missing,', ')..'.')
        local nearest,offset,distance
        for _,name in ipairs(missing) do
            local candidate=world and A.waypoint_offset(frame,world,name)
            if candidate then
                local squared=candidate.east_m^2+candidate.north_m^2
                if not distance or squared<distance then nearest,offset,distance=name,candidate,squared end
            end
        end
        if nearest then
            tell(player,string.format('Closest unframed stop: %s centerline · E %+.1f m / N %+.1f m.',
                nearest,offset.east_m,offset.north_m))
            tell(player,'Straight-line reference offsets only; follow safe ground. No radar dot or route is set.')
        end
    end
    -- The angle check needs two separated wagon positions, not just a
    -- different panorama face caused by turning the same wagon in place.
    if separation>1e-9 then
        for _,id in ipairs(GSA.bus_lane.required_stop_ids()) do
            if reference[id] and current[id] then
                local angle,reason=GSA.bus_reference_sweep.practice_pair_angle((saved.rays or {})[id],(rays or {})[id])
                local result=angle and string.format("%.1f° acute angle; forward rays pass the practice geometry check.",angle)
                    or pair_advice[reason]
                tell(player,stop_label(id)..' · '..result)
            end
        end
    elseif #shared>0 then
        tell(player,'The wagon has not changed position. Move along the open lane before taking the second view.')
    end
    tell(player,'A different face at the same point is not a wider baseline. Planning only; no image quality or credit.')
end
addCommandHandler(cmd,function(player,_,action,label,stop,first,second)
    if not isElement(player) or getElementType(player)~='player' then return end
    if action=='layout' then original_layout(player,label); return end
    if action=='deadline' then deadline_preview(player,label); return end
    if action=='unload' then original_upload_lesson(player,label,stop); return end
    if action=='marker' and label=='clear' then
        stop_guide_auto(plans[player])
        clear_marker(plans[player])
        tell(player,'Practice radar dot cleared.')
        return
    end
    if action=='targets' and label=='clear' then
        clear_targets(plans[player])
        tell(player,'Private modeled sign-centre targets cleared.')
        return
    end
    if action=='timed' and label=='stop' then
        stop_timed(plans[player])
        tell(player,'Timed practice stopped; temporary sweeps remain for review.')
        return
    end
    if action=='cancel' then
        clear_plan(player)
        tell(player,'Modeled lane cleared.')
        return
    end
    if not action or (action~='start' and action~='check' and action~='pose' and action~='signals' and action~='rays' and action~='accuracy' and action~='stops' and action~='waypoint' and action~='marker' and action~='guide' and action~='preview' and action~='quality' and action~='record' and action~='timed' and action~='targets' and action~='review' and action~='snapshot' and action~='readiness') then
        tell(player,'In your owned survey wagon on a clear, level outdoor site, use /'..cmd..' start.')
        tell(player,'Your starting direction defines local north. Use /'..cmd..' check, pose, signals, rays, accuracy, stops, waypoint, marker, guide, preview, quality, record, timed, targets, review, snapshot, readiness, layout, unload, deadline or cancel. No campaign credit.')
        return
    end
    local vehicle=is_driver(player)
    if not vehicle then tell(player,'Drive the survey wagon you own to check a modeled lane.'); return end
    local account=getPlayerAccount(player)
    if not account or isGuestAccount(account) then tell(player,'Log in to use the owned wagon.'); return end
    local dimension,interior=getElementDimension(vehicle),getElementInterior(vehicle)
    if dimension~=getElementDimension(player) or interior~=0 or interior~=getElementInterior(player) then
        tell(player,'Use the wagon outdoors in its original dimension.')
        return
    end
    local plan=plans[player]
    if action=='start' then
        if plan then tell(player,'Cancel the existing modeled lane before setting a new corner.'); return end
        local vx,vy,vz=getElementVelocity(vehicle)
        local mat=getElementMatrix(vehicle,false)
        if not finite(vx) or not finite(vy) or not finite(vz) or vx^2+vy^2+vz^2>0.004^2
            or not mat or not mat[3] or not finite(mat[3][3]) or mat[3][3]<0.98 then
            tell(player,'Stop on a clear, level outdoor site before setting the corner.')
            return
        end
        local raw=mat[2]
        local frame=A.new(position(vehicle),raw and {raw[1],raw[2],raw[3]})
        if not frame then tell(player,'The parked wagon heading could not be read.'); return end
        plan={account=account,vehicle=vehicle,dimension=dimension,frame=frame}
        plans[player]=plan
        tell(player,'Modeled corner set. The Port leg extends 230 m ahead; the Waterfront leg extends 230 m to the right.')
    end
    if not plan then tell(player,'Set the modeled lane with /'..cmd..' start first.'); return end
    if plan.account~=account or plan.vehicle~=vehicle or plan.dimension~=dimension then
        tell(player,'This modeled lane belongs to the original wagon and dimension. Cancel to set another.')
        return
    end
    if action=='targets' then show_targets(player,plan,label); return end
    if action=='timed' then timed_practice(player,plan,label); return end
    if action=='review' then review_sweeps(player,plan,label,stop,first,second); return end
    if action=='readiness' then capture_readiness(player,plan,vehicle,label); return end
    if action=='signals' then
        tell(player,'Signal examples only: modeled sky, not your current fix or campaign progress.')
        for _,example in ipairs(Signals.examples()) do tell(player,example) end
        return
    end
    if action=='rays' then
        if label=='range' then
            tell(player,'Pair range examples only: synthetic target; no images collected or campaign credit.')
            for _,example in ipairs(Rays.range_examples()) do tell(player,example) end
            return
        end
        tell(player,'Reconstruction examples only: a prepared Port stop, no images collected or campaign credit.')
        for _,example in ipairs(Rays.examples()) do tell(player,example) end
        return
    end
    if action=='accuracy' then
        tell(player,'Independent-check examples only: prepared coordinates, no delivery or campaign credit.')
        for _,example in ipairs(Rays.check_examples()) do tell(player,example) end
        return
    end
    if action=='stops' then
        tell(player,'Stop inventory examples only: prepared photos, no delivery or campaign credit.')
        for _,example in ipairs(Rays.stop_examples()) do tell(player,example) end
        return
    end
    if action=='guide' then
        if label=='auto' or label=='pause' then guide_auto(player,plan,vehicle,label);return end
        show_guide(player,plan,vehicle,label)
        return
    end
    if action=='marker' then
        if plan.guide_step then tell(player,'Use guide clear before placing a manual marker.'); return end
        set_marker(player,plan,label)
        return
    end
    if action=='waypoint' then
        local offset,reason=A.waypoint_offset(plan.frame,position(vehicle),label)
        if not offset then
            if reason=='unknown_bus_stop' then
                tell(player,'Use /'..cmd..' waypoint port-01 to port-03, or waterfront-01 to waterfront-03.')
            else
                tell(player,'The wagon position could not be read.')
            end
            return
        end
        tell(player,string.format('%s: opposite the sign, on the modeled centerline. From here: E %+.1f m, N %+.1f m.',
            label,offset.east_m,offset.north_m))
        tell(player,'Offsets use your original starting direction as north. No route or capture is set.')
        return
    end
    if action=='snapshot' and label=='clear' then
        if not plan.last_framing and not plan.second_framing then
            tell(player,'No practice framings to clear. The modeled lane and radar guide are unchanged.')
            return
        end
        plan.last_framing=nil
        plan.second_framing=nil
        tell(player,'Practice framings cleared. The modeled lane and radar guide are unchanged.')
        return
    end
    if action=='snapshot' and label=='last' then
        local saved=plan.last_framing
        if not saved then tell(player,'No reference snapshot yet. Use /'..cmd..' snapshot in the lane during its survey window.'); return end
        tell(player,string.format('Last simulated snapshot: %02d:%02d · E %+.1f m / N %+.1f m from the corner.',
            saved.hour,saved.minute,saved.east_m,saved.north_m))
        show_framing(player,saved.labels)
        return
    end
    if action=='snapshot' and label=='pair' then
        local first,second=plan.last_framing,plan.second_framing
        if not first or not second then
            tell(player,'Remember two practice framings with /'..cmd..' snapshot, then snapshot second.')
            return
        end
        tell(player,string.format('Stored framings: %02d:%02d first and %02d:%02d second. No new framing or live route is calculated.',
            first.hour,first.minute,second.hour,second.minute))
        compare_framing(player,first,second,second.labels,plan.frame,nil,second.rays,true)
        return
    end
    local compare=action=='snapshot' and label=='compare'
    local second=action=='snapshot' and label=='second'
    if second and not plan.last_framing then
        tell(player,'Remember the first framing with /'..cmd..' snapshot before keeping a second.')
        return
    end
    if compare and not plan.last_framing then
        tell(player,'No reference snapshot yet. Remember one with /'..cmd..' snapshot first.')
        return
    end
    if action=='snapshot' and label~=nil and not compare and not second then
        tell(player,'Use /'..cmd..' snapshot to remember this framing, snapshot last to review it, snapshot compare, snapshot second then snapshot pair, or snapshot clear.')
        return
    end
    if action=='record' and plan.timed then tell(player,'Stop timed practice before manual record.'); return end
    if action=='preview' or action=='snapshot' or action=='quality' or action=='record' then
        local hour,minute=getTime()
        local world=position(vehicle)
        local view=A.read(plan.frame,world,hour,minute)
        if not view then tell(player,'This position or in-game clock reading is unavailable.'); return end
        if not view.window_open then tell(player,'Reference preview is open from 10:00 to before 16:00.'); return end
        if not view.in_lane then tell(player,'Return to the modeled Bus Corridor lane before previewing.'); return end
        local sec=hour*3600+minute*60
        local motion=M.read(plan.frame,getElementMatrix(vehicle,false),{getElementVelocity(vehicle)},sec)
        if not motion then tell(player,'The vehicle pose or motion could not be read.'); return end
        if action=='quality' then quality_preview(player,motion,sec,label); return end
        if action=='record' then record_sweep(player,plan,motion,sec,label); return end
        local labels,_,rays=GSA.bus_reference_sweep.preview_clear_reference(motion,sec,action=='snapshot')
        if not labels then tell(player,'The reference panorama could not be projected.'); return end
        if compare then
            compare_framing(player,plan.last_framing,view,labels,plan.frame,world,rays)
            return
        end
        if action=='snapshot' then
            -- At most two temporary clear-scene framing/ideal ray sets
            -- per plan. No photos, account records or official evidence.
            local snapshot={hour=hour,minute=minute,east_m=view.east_m,north_m=view.north_m,labels=labels,rays=rays}
            if second then
                plan.second_framing=snapshot
                tell(player,'Second simulated framing remembered. Use /'..cmd..' snapshot pair to compare the two.')
            else
                plan.last_framing=snapshot
                plan.second_framing=nil
                tell(player,'Simulated framing remembered for this practice only. No real obstructions, images or credit.')
            end
        else
            tell(player,'Clear-scene reference preview from this wagon pose. No real obstructions, images or credit.')
        end
        show_framing(player,labels)
        return
    end
    if action=='pose' then
        local hour,minute=getTime()
        local view=A.read(plan.frame,position(vehicle),hour,minute)
        if not view then tell(player,'This position or in-game clock reading is unavailable.'); return end
        local motion=M.read(plan.frame,getElementMatrix(vehicle,false),{getElementVelocity(vehicle)},hour*3600+minute*60)
        if not motion then tell(player,'The vehicle pose or motion could not be read.'); return end
        local vel=motion.velocity_enu_mps
        tell(player,string.format('Physical pose: heading %.1f°, pitch %+.1f°; velocity E %+.2f / N %+.2f / U %+.2f m/s.',
            math.deg(motion.heading_cw_from_north_rad)%360,math.deg(motion.pitch_rad),vel[1],vel[2],vel[3]))
        tell(player,'Modeled frame from this wagon, not a GNSS estimate or a photo.')
        return
    end
    show(player,plan,vehicle)
end)
for _,event in ipairs({'onPlayerLogin','onPlayerLogout','onPlayerQuit'}) do
    addEventHandler(event,root,function() clear_plan(source) end)
end
addEventHandler('onPlayerWasted',root,function()
    local plan=plans[source]
    if plan and plan.guide_auto then stop_guide_auto(plan);clear_marker(plan) end
    stop_timed(plan);clear_targets(plan)
end)
addEventHandler('onPlayerVehicleExit',root,function(vehicle)
    local plan=plans[source]
    if plan and plan.vehicle==vehicle then stop_guide_auto(plan); stop_timed(plan); clear_targets(plan); clear_marker(plan) end
end)
for _,event in ipairs({'onElementDimensionChange','onElementInteriorChange'}) do
    addEventHandler(event,root,function()
        -- The source may be the vehicle or its occupant. Clearing the
        -- marker does not reset the reference frame or a remembered view.
        stop_guide_auto(plans[source])
        stop_guide_auto(guide_vehicles[source])
        clear_targets(plans[source])
        clear_targets(target_vehicles[source])
        stop_timed(plans[source])
        stop_timed(timed_vehicles[source])
        clear_marker(plans[source])
        clear_marker(marked_vehicles[source])
    end)
end
addEventHandler('onElementDestroy',root,function()
    stop_guide_auto(guide_vehicles[source])
    clear_targets(target_vehicles[source])
    local plan=target_elements[source]
    if plan then
        target_elements[source]=nil
        -- The source is already being destroyed by the engine. Avoid
        -- attempting to destroy it a second time during cleanup.
        for i=#plan.targets,1,-1 do if plan.targets[i]==source then table.remove(plan.targets,i) end end
        clear_targets(plan)
    end
    stop_timed(timed_vehicles[source])
    clear_marker(marked_vehicles[source])
end)


-- Same exact selection worksheet as the shared fixture. This command
-- deliberately works without a wagon, plan, account or live clock.
addCommandHandler('gsabusfractionpractice',function(player, _, language)
    if not isElement(player) or getElementType(player)~='player' then return end
    if language and language~='en' and language~='pt' then
        return tell(player,'Use /gsabusfractionpractice [en|pt].')
    end
    local pt=language=='pt'
    local I=GSA.bus_inventory
    local source=I.intermediate_scope_examples()
    tell(player,pt and 'Exercício de referência: fração intermediária de imagens, sem progresso de campanha.'
        or 'Reference exercise: intermediate image fraction only, no campaign progress.')
    tell(player,pt and 'Contam faces panorâmicas distintas que observam uma das seis placas, das 10h até antes das 16h. Uma face inválida elegível permanece no denominador.'
        or 'Count distinct panoramic faces observing a required stop, from 10:00 until before 16:00. An eligible failed face remains in the denominator.')
    for _,id in ipairs({'inclusive-limit','one-more-invalid'}) do
        local r=I.scope(source.cases[id],source.faces)
        local selected=#r.full_selected_sweep_ids
        local eligible=#r.fraction_face_ids
        local percentage=string.format('%.2f',100*r.valid_image_fraction)
        if pt then percentage=percentage:gsub('%.',',') end
        local verdict=pt and (r.valid_image_fraction_passed and 'PASSA' or 'NÃO PASSA')
            or (r.valid_image_fraction_passed and 'PASSES' or 'FAILS')
        tell(player,string.format(pt and '%d/%d = %s%% (%s); %d faces selecionadas, %d fora da fração.'
            or '%d/%d = %s%% (%s); %d selected faces, %d outside the fraction.',
            r.valid_face_count,eligible,percentage,verdict,selected,selected-eligible))
    end
    tell(player,pt and 'As quatro faces fora da fração continuam selecionadas: 09:59:59, 16:00:00, câmera não panorâmica e feição não relacionada.'
        or 'The four outside faces remain selected: 09:59:59, 16:00:00, a non-panoramic camera and an unrelated feature.')
    tell(player,pt and 'Isto não avalia privacidade, formato, reconstrução, checagens ou entrega.'
        or 'This does not assess privacy, format, reconstruction, independent checks or delivery.')
end)

-- Prepared original physical-step arithmetic, not a native resource reading.
addCommandHandler('gsabusautonomy',function(player,_,language,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    if extra~=nil or (language and language~='en' and language~='pt') then
        return tell(player,'Use /gsabusautonomy [en|pt].')
    end
    local pt=language=='pt'
    tell(player,pt and 'Exercício: autonomia física, sem leitura de recursos nativos.'
        or 'Reference exercise: physical autonomy, not native resource readings.')
    local car=Readiness.profile_resources('car')
    tell(player,string.format(pt and 'Carro: %d s de autonomia inicial e %d unidades de armazenamento.'
        or 'Car: %d s initial autonomy and %d storage units.',car.autonomy_s,car.capacity_units))
    local moving=Readiness.mounted_autonomy_step('car',20,.25,{.3,.4,0})
    local still=Readiness.mounted_autonomy_step('car',20,.25,{0,0,1})
    local text=string.format(pt and 'Passo de 0,25 s: deslocamento horizontal de 0,50 m: %.2f s restantes; somente vertical: %.2f s.'
        or '0.25 s step: 0.50 m horizontal displacement leaves %.2f s; vertical only leaves %.2f s.',moving,still)
    if pt then text=text:gsub('%.(%d%d)',',%1') end
    tell(player,text)
    tell(player,pt and 'O tempo físico de movimento é debitado, não a distância nem o relógio da cidade. O envio libera armazenamento sem recarregar autonomia.'
        or 'Debit moving physical time, not distance or city calendar. Offload clears storage without refilling autonomy.')
end)
