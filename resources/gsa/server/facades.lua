-- Server-owned synthetic MMS training. No remotely triggered coordinates or rewards.
-- Existing world geometry is not queried: this increment uses virtual targets.
local F,S,J,P,Q,N,K=GSA.facades,GSA.science,GSA.codec,GSA.platform,GSA.quality,GSA.navigation,GSA.calibration
local sessions={}
local actionTimes={}
local feedback={}
local auto={}
local navTrackers={}
local fleets={}
local fleetKey='gsa.fleet.v1'
local function newMount(seed)
    return {
        revision=1,disturbed=false,seed=seed or 4099,impact_count=0,
        physical={lever_delta_m={0,0,0},boresight_rpy_rad={0,0,0}},
        estimated={lever_delta_m={0,0,0},boresight_rpy_rad={0,0,0}}
    }
end
local function copyMountAdj(m)
    return {
        lever_delta_m={m.lever_delta_m[1],m.lever_delta_m[2],m.lever_delta_m[3]},
        boresight_rpy_rad={m.boresight_rpy_rad[1],m.boresight_rpy_rad[2],m.boresight_rpy_rad[3]}
    }
end
local function tell(p,msg) feedback[p]=msg;outputChatBox('[GSA MMS] '..msg,p,180,230,255) end
local function valid(p) return isElement(p) and getElementType(p)=='player' end
local function accountKey(p)
    local a=getPlayerAccount(p)
    if not a or isGuestAccount(a) then return nil end
    return a
end
local key='gsa.facade.training.v1'
local trainingHalfWidth=30
local panelCenters={
    ['facade-a']={-3,12,2},
    ['facade-b']={0,12,2},
    ['facade-c']={3,12,2}
}
-- Independent synthetic check observations from the Gate B scene. Keep them
-- out of acquisition and reconstruction so QC can measure a known discrepancy.
local checkpoints={
    ['facade-a']={-3,12,2.03},
    ['facade-b']={0,12,2.03},
    ['facade-c']={3,12,2.03}
}
local function sceneENU(session,offsets)
    local out={}
    for _,id in ipairs(F.ids) do
        out[id]=S.from_engine(S.add(session.anchor,offsets[id]))
    end
    return out
end
-- Virtual obstruction, separate from GTA collision data.
local localOccluders={{min={5.5,5,0},max={6.5,6,4}}}
local function occluders(session)
    local a=S.from_engine(session.anchor)
    local out={}
    for i,box in ipairs(localOccluders) do
        out[i]={min=S.add(a,box.min),max=S.add(a,box.max)}
    end
    return out
end
local function playerFrame(p)
    local x,y,z=getElementPosition(p)
    return {x,y,z+1}
end
local function vehicleProfile(vehicle)
    local kind=getVehicleType(vehicle)
    return kind=='BMX' and 'bicycle' or (kind=='Automobile' and 'car' or nil)
end
local function platformFrame(p)
    local vehicle=getPedOccupiedVehicle(p)
    if vehicle then
        if getVehicleOccupant(vehicle,0)~=p then return nil,'driver_required' end
        local profile=vehicleProfile(vehicle)
        if not profile then return nil,'unsupported_vehicle' end
        local x,y,z=getElementPosition(vehicle)
        local rx,ry,rz=getElementRotation(vehicle,'ZXY')
        local position=S.from_engine({x,y,z})
        local body,err=P.body_rotation(rx,ry,rz)
        if not body then return nil,err end
        local pose=P.pose_from_body(position,body,P.profiles[profile])
        return {position=position,pose=pose,body_to_enu_xyzw=body,profile=profile,key=vehicle}
    end
    local x,y,z=getElementPosition(p)
    local position=S.from_engine({x,y,z})
    return {position=position,pose=P.pose(position,0,P.profiles.handheld),body_to_enu_xyzw={0,0,0,1},profile='handheld',key=p}
end
local function eligible(p,s)
    return getElementDimension(p)==s.dimension and getElementInterior(p)==s.interior
end
local function inTrainingArea(position,s)
    return math.abs(position[1]-s.anchor[1])<=trainingHalfWidth
        and math.abs(position[2]-s.anchor[2])<=trainingHalfWidth
end
-- Save the anchor and world as well as the observation and settlement state.
local function ledgerCoords(s)
    return (s.paid or s.data.settled) and 400 or s.data.payment
end
local function persist(p,s)
    local a=accountKey(p)
    if not a then return false end
    return setAccountData(a,key,J.encode(s))
end
local function start(p)
    if not valid(p) then return end
    if sessions[p] then tell(p,'Training already active.');return end
    local a=accountKey(p)
    local raw=a and getAccountData(a,key)
    if raw and raw~=false then
        local ok,stored=pcall(J.decode,raw)
        if not ok or type(stored)~='table' or type(stored.anchor)~='table' or type(stored.anchor[1])~='number'
            or type(stored.anchor[2])~='number' or type(stored.anchor[3])~='number'
            or type(stored.dimension)~='number' or type(stored.interior)~='number' then
            tell(p,'Saved training is invalid; not overwritten.');return
        end
        local loaded,data=pcall(function() return F.restore(J.encode(stored.data)) end)
        if not loaded then tell(p,'Saved observations invalid; not overwritten.');return end
        stored.data=data;stored.paid=(stored.paid==true) or (stored.data.settled==true)
        stored.mount=stored.mount or newMount()
        sessions[p]=stored
        tell(p,'Restored training. /gsastatus shows progress.');return
    end
    local pos=playerFrame(p)
    local s={anchor={pos[1],pos[2],pos[3]-1},dimension=getElementDimension(p),
        interior=getElementInterior(p),paid=false,mount=newMount(),data=F.new(true)}
    if a and not persist(p,s) then tell(p,'Save failed; training did not start. Retry starting.');return end
    sessions[p]=s
    tell(p,'Synthetic camera training: three virtual targets 12 m north. Move east/west at least 2 m between captures. /gsacapture, /gsastatus, /gsadeliver.')
    if not a then tell(p,'Guest session: no durable save or payment. Log in before starting for persistence.') end
end
local limitMessage='Observation log full. Use /gsarecollect to start a fresh pass.'
-- Give one actionable hint when several panels fail in the same exposure.
local captureHints={
    {'observation_limit',limitMessage},
    {'motion_blur','Slow down to reduce motion blur.'},
    {'synthetic_occlusion','Move to clear the virtual obstruction.'},
    {'grazing_view','Approach the panels from the south.'},
    {'behind_camera','Keep panels north on foot or to the left of the vehicle.'},
    {'outside_image','Back away or try the Wide lens.'}
}
local function stepTracker(p,session,frame,velocity,sampleMs)
    local tracker=navTrackers[p]
    if tracker and tracker.last_sample_ms then
        if sampleMs==tracker.last_sample_ms and tracker.last_est then return tracker.last_est end
        if sampleMs<tracker.last_sample_ms then tracker=nil end
    end
    if not tracker then
        tracker={seed=1009+#session.data.observations*37}
        navTrackers[p]=tracker
    end
    tracker.last_sample_ms=sampleMs
    local est=N.track_sample(tracker,{
        time_s=sampleMs/1000,
        position_enu_m=frame.position,
        velocity_enu_mps=velocity,
        body_to_enu_xyzw=frame.body_to_enu_xyzw,
        heading_rad=(frame.profile=='handheld') and 0 or nil,
        key=frame.key
    })
    tracker.last_est=est
    return est
end
local function capture(p,quiet,frame)
    if not valid(p) then return end
    local s=sessions[p]
    if not s or not eligible(p,s) then tell(p,'Start training in the same interior/dimension.');return end
    if s.data.settled then tell(p,'Already delivered.');return end
    if #s.data.observations>=F.observation_limit then tell(p,limitMessage);return end
    -- An interruption cancels new exposures only; committed observations stay.
    if isPedDead(p) then if not quiet then tell(p,'Acquisition interrupted. Respawn to continue.') end;return end
    if not frame then
        local err
        frame,err=platformFrame(p)
        if not frame then if not quiet then tell(p,err) end;return end
    end
    local pos=S.to_engine(frame.position)
    if not inTrainingArea(pos,s) then
        if not quiet then tell(p,'Return to the training area.') end;return
    end
    local pose=frame.pose
    if frame.profile~='handheld' and s.mount then
        pose=P.pose_from_body(frame.position,frame.body_to_enu_xyzw,P.profiles[frame.profile],s.mount.physical)
    end
    local targets=sceneENU(s,panelCenters);local count=0
    local committedCount=#s.data.observations
    local vx,vy,vz=getElementVelocity(frame.key)
    if type(vx)~='number' or type(vy)~='number' or type(vz)~='number' then
        if not quiet then tell(p,'Velocity unavailable; no exposure.') end;return
    end
    local velocity={vx*50,vy*50,vz*50}
    local boxes=occluders(s);local rejected={}
    local sampleMs=getTickCount()%4294967296
    local poseSource=s.data.pose_source or 'ideal'
    local estAdj=(frame.profile~='handheld' and s.mount) and s.mount.estimated or nil
    local obsPose=(frame.profile=='handheld') and frame.pose
        or P.pose_from_body(frame.position,frame.body_to_enu_xyzw,P.profiles[frame.profile],estAdj)
    if poseSource=='gnss_imu' then
        local est=stepTracker(p,s,frame,velocity,sampleMs)
        obsPose=(frame.profile=='handheld')
            and P.pose(est.position_enu_m,est.heading_rad,P.profiles.handheld)
            or P.pose_from_body(est.position_enu_m,est.body_to_enu_xyzw,P.profiles[frame.profile],estAdj)
    end
    local origin=obsPose.origin
    local lens=F.lenses[s.data.lens]
    local camera={calibration_id=s.data.lens,sample_ms=sampleMs,exposure_s=Q.exposure_s,
        platform=frame.profile,pose_source=poseSource}
    -- Synthetic acquisition projects true scene geometry; stored observations use the active pose provider.
    for _,id in ipairs(F.ids) do
        local image,reason=Q.capture(lens.intrinsics,pose,targets[id],velocity,boxes)
        if image then
            local o={id='capture-'..(#s.data.observations+1),feature_id=id,pixel=image.pixel,
                origin=origin,heading=obsPose.heading,camera_to_enu_xyzw=obsPose.camera_to_enu_xyzw,
                tick=math.floor(sampleMs%2147483648*0.06),camera=camera,
                qualified=true,cells=image.cells,blur_px=image.blur_px}
            local ok,why=F.acquire(s.data,o);if ok then count=count+1 else rejected[why]=true end
        else rejected[reason or 'invalid_exposure']=true end
    end
    -- Authenticated captures are committed as one exposure. A rejected write
    -- must not appear in the HUD, QC product or a later settlement.
    if count>0 and accountKey(p) and not persist(p,s) then
        for i=#s.data.observations,committedCount+1,-1 do s.data.observations[i]=nil end
        local wasAutomatic=auto[p]~=nil
        auto[p]=nil
        tell(p,wasAutomatic and 'Save failed; exposure discarded and automatic capture stopped.'
            or 'Save failed; exposure discarded. Retry capture.')
        return
    end
    if #s.data.observations>=F.observation_limit then auto[p]=nil end
    local message=string.format('%s: %d accepted.',frame.profile,count)
    local hint
    for _,option in ipairs(captureHints) do
        if rejected[option[1]] then hint=option[2];break end
    end
    if hint then
        message=message..' '..hint
    elseif next(rejected) then
        message=message..' Some observations could not be recorded. Try another position.'
    end
    if quiet then feedback[p]=message else tell(p,message) end
end
local function recollect(p,confirmation)
    local s=sessions[p]
    if not s or s.data.settled then tell(p,'Start an unsettled contract first.');return end
    if confirmation~='confirm' then
        tell(p,'To clear all observations from this unfinished survey, type /gsarecollect confirm.')
        return
    end
    local previous=s.data.observations
    s.data.observations={}
    if accountKey(p) and not persist(p,s) then
        s.data.observations=previous
        tell(p,'Save failed; observations kept.')
        return
    end
    auto[p]=nil;navTrackers[p]=nil
    tell(p,'Observation log cleared. Start a fresh pass from the same training area.')
end
local function newSurvey(p,confirmation)
    local s=sessions[p]
    if not s then tell(p,'Use /gsastart first.');return end
    if isPedDead(p) then tell(p,'Respawn before starting a new survey area.');return end
    if confirmation~='confirm' then
        tell(p,'To move the training area here and start a fresh survey (keeping your Coords ledger), type /gsanew confirm.')
        return
    end
    local pos=playerFrame(p)
    local nextSession={anchor={pos[1],pos[2],pos[3]-1},dimension=getElementDimension(p),
        interior=getElementInterior(p),paid=(s.paid==true or s.data.settled==true),mount=newMount(),data=F.new(true)}
    nextSession.data.lens=s.data.lens
    if accountKey(p) and not persist(p,nextSession) then
        tell(p,'Save failed; previous survey kept.')
        return
    end
    sessions[p]=nextSession
    auto[p]=nil;navTrackers[p]=nil
    tell(p,'New training area set 12 m north. Previous observations cleared.')
end
local function status(p)
    if not valid(p) then return end
    local s=sessions[p];if not s then tell(p,'Use /gsastart.');return end
    local product=F.process(s.data);local q=F.evaluate(product,sceneENU(s,checkpoints))
    local missingLabels={}
    for _,id in ipairs(product.missing) do
        local reason=product.diagnostics and product.diagnostics[id]
        missingLabels[#missingLabels+1]=reason and (id..' ('..reason..')') or id
    end
    local missingText=#missingLabels>0 and table.concat(missingLabels,', ') or 'none'
    tell(p,string.format('Reconstructed %d/3 features; QC %s; missing: %s',#product.points,q.status,missingText))
    if q.rmse_m then tell(p,string.format('Independent synthetic RMSE %.3f m',q.rmse_m)) end
    if product.coverage_required then tell(p,string.format('Sampled area: %d/%d m2 (%.0f%%)',product.covered_area_m2,product.required_area_m2,100*product.area_coverage)) end
    tell(p,string.format('Training anchor: %.1f %.1f %.1f; ledger: %d Coords',s.anchor[1],s.anchor[2],s.anchor[3],ledgerCoords(s)))
end
local function fleetOf(p)
    if fleets[p] then return fleets[p] end
    local a=accountKey(p);if not a then return nil end
    local raw=getAccountData(a,fleetKey)
    local state=GSA.fleet.new()
    if raw then
        local ok,restored=pcall(GSA.fleet.restore,raw)
        if not ok then return nil end -- corrupt save: refuse rather than reset progression
        state=restored
    end
    fleets[p]=state
    return state
end
local function saveFleet(p,state)
    local a=accountKey(p)
    return a~=nil and setAccountData(a,fleetKey,GSA.fleet.encode(state))
end
-- Teaching stars from QC: approved is 1 star; independent RMSE within 0.05 m earns a second.
local function starsFor(q) return (q.rmse_m and q.rmse_m<=0.05) and 2 or 1 end
local function recordFleetDelivery(p,q,alreadyPaid)
    local f=fleetOf(p);if not f then return false end
    local stars=starsFor(q)
    local before=GSA.codec.encode(f)
    local ok=GSA.fleet.record_delivery(f,{id='facade-training:stars'..stars,product='facade',stars=stars,
        payment_coords=alreadyPaid and 0 or 400})
    if ok and not saveFleet(p,f) then fleets[p]=GSA.fleet.restore(before);return false end
    return ok
end
local function showFleet(p)
    local f=fleetOf(p)
    if not f then tell(p,'Log in to use your fleet.');return end
    local names={}
    for name in pairs(f.owned) do names[#names+1]=name end
    table.sort(names)
    tell(p,string.format('Fleet: %s; %d Coords; facade stars %d',table.concat(names,', '),f.balance,f.best_stars.facade or 0))
end
local function buyPlatform(p,name)
    local f=fleetOf(p)
    if not f then tell(p,'Log in to use your fleet.');return end
    if type(name)~='string' then tell(p,'Usage: /gsabuy <platform>');return end
    local before=GSA.fleet.encode(f)
    local ok,why=GSA.fleet.buy(f,name)
    if not ok then tell(p,'Cannot buy '..name..': '..why);return end
    if not saveFleet(p,f) then fleets[p]=GSA.fleet.restore(before);tell(p,'Save failed; purchase cancelled.');return end
    tell(p,'Purchased '..name..'. Balance: '..f.balance..' Coords.')
end
local function deliver(p)
    if not valid(p) then return end
    local s=sessions[p];if not s or not eligible(p,s) then tell(p,'Use /gsastart in the training area.');return end
    if not accountKey(p) then tell(p,'Log in and restart training to settle durably.');return end
    local alreadyPaid=s.paid==true
    local q=F.deliver(s.data,sceneENU(s,checkpoints))
    if q.status=='approved' then
        s.paid=true
        if not persist(p,s) then
            s.data.settled=false;s.data.payment=0;s.paid=alreadyPaid
            tell(p,'Save failed; no payment committed.');return
        end
        recordFleetDelivery(p,q,alreadyPaid)
        tell(p,alreadyPaid and 'Delivered practice replay. Training ledger remains 400 Coords (paid once).'
            or 'Delivered. Training ledger: 400 Coords (not GTA cash).')
    else tell(p,q.status..(q.reason and ': '..q.reason or '')..'; use /gsastatus.') end
end

-- Only a presentation projection is sent; no observations, account IDs or payment inputs.
local function snapshot(p)
    local session=sessions[p]
    local view={active=session~=nil,message=feedback[p] or '',can_save=accountKey(p)~=nil}
    if session then
        local product=F.process(session.data)
        local q=F.evaluate(product,sceneENU(session,checkpoints))
        local complete,counts={},{}
        for _,point in ipairs(product.points) do complete[point.feature_id]=true end
        for _,o in ipairs(session.data.observations) do
            if o.qualified then counts[o.feature_id]=(counts[o.feature_id] or 0)+1 end
        end
        view.anchor=session.anchor;view.dimension=session.dimension;view.interior=session.interior
        view.training_half_width_m=trainingHalfWidth
        view.total=#session.data.observations;view.reconstructed=#product.points
        view.limit_reached=view.total>=F.observation_limit
        view.status=q.status;view.rmse=q.rmse_m;view.reason=q.reason
        view.coverage=product.area_coverage;view.coverage_required=product.coverage_required
        view.area_m2=product.covered_area_m2;view.required_area_m2=product.required_area_m2
        view.settled=session.data.settled;view.payment=ledgerCoords(session)
        view.paid=view.payment>0
        view.lens=F.lenses[session.data.lens].name
        view.pose_source=session.data.pose_source or 'ideal'
        view.pose_sigma_m=(view.pose_source=='gnss_imu' and navTrackers[p] and N.position_sigma_m(navTrackers[p].nav)) or nil
        view.mount_disturbed=(session.mount and session.mount.disturbed==true) or false
        view.mount_revision=(session.mount and session.mount.revision) or 1
        view.auto=auto[p]~=nil
        view.wasted=isPedDead(p)==true
        local frame=platformFrame(p);view.platform=frame and frame.profile or 'unavailable'
        view.targets={}
        for i,id in ipairs(F.ids) do
            local position=S.add(session.anchor,panelCenters[id])
            view.targets[i]={id=id,x=position[1],y=position[2],z=position[3],
                count=counts[id] or 0,complete=complete[id]==true,
                diagnostic=product.diagnostics and product.diagnostics[id] or nil,
                cells=product.covered_cells[id]}
        end
        view.occluders={}
        for i,box in ipairs(localOccluders) do
            view.occluders[i]={min=S.add(session.anchor,box.min),max=S.add(session.anchor,box.max)}
        end
    end
    triggerClientEvent(p,'gsa:surveySnapshot',resourceRoot,view)
end
local function toggleAuto(p)
    local session=sessions[p]
    if auto[p] then auto[p]=nil;tell(p,'Automatic acquisition stopped.');return end
    if not session or session.data.settled then tell(p,'Start an unsettled contract first.');return end
    if #session.data.observations>=F.observation_limit then tell(p,limitMessage);return end
    if isPedDead(p) then tell(p,'Respawn before enabling automatic capture.');return end
    local frame,err=platformFrame(p)
    if not frame then tell(p,err);return end
    auto[p]={};tell(p,'Automatic distance-triggered acquisition enabled.')
end
local function switchLens(p)
    local session=sessions[p]
    if not session or session.data.settled then tell(p,'Start an unsettled contract first.');return end
    local previous=session.data.lens
    local nextLens=previous==F.standard and F.wide or F.standard
    session.data.lens=nextLens
    if accountKey(p) and not persist(p,session) then
        session.data.lens=previous
        tell(p,'Could not save lens selection.')
        return
    end
    tell(p,F.lenses[nextLens].name..' lens equipped for subsequent exposures.')
end
local function switchPose(p)
    local session=sessions[p]
    if not session or session.data.settled then tell(p,'Start an unsettled contract first.');return end
    local previous=session.data.pose_source or 'ideal'
    local nextMode=previous=='ideal' and 'gnss_imu' or 'ideal'
    session.data.pose_source=nextMode
    if accountKey(p) and not persist(p,session) then
        session.data.pose_source=previous
        tell(p,'Could not save pose mode.')
        return
    end
    navTrackers[p]=nil
    tell(p,nextMode=='gnss_imu'
        and 'GNSS/IMU noisy pose enabled for subsequent exposures.'
        or 'Ideal teaching pose enabled for subsequent exposures.')
end
local function calibrateMount(p)
    if not valid(p) then return end
    local s=sessions[p]
    if not s or s.data.settled or not eligible(p,s) then tell(p,'Start an unsettled contract in the training area.');return end
    if isPedDead(p) then tell(p,'Respawn before calibrating.');return end
    local frame,err=platformFrame(p)
    if not frame then tell(p,err);return end
    if frame.profile=='handheld' then tell(p,'Enter a bicycle or car to calibrate the vehicle mount.');return end
    if not inTrainingArea(S.to_engine(frame.position),s) then tell(p,'Return to the training area.');return end
    local vx,vy,vz=getElementVelocity(frame.key)
    if type(vx)~='number' or type(vy)~='number' or type(vz)~='number' then tell(p,'Velocity unavailable.');return end
    local speed=math.sqrt(vx*vx+vy*vy+vz*vz)*50
    if speed>=0.05 then tell(p,'Stop the vehicle before calibrating the mount.');return end

    s.mount=s.mount or newMount()
    local prof=P.profiles[frame.profile]
    local nomLever={-prof.lever[2],prof.lever[1],prof.lever[3]}
    local nomCam=P.nominal_camera_to_body(prof)
    local physMount=K.mount_params(S.add(nomLever,s.mount.physical.lever_delta_m),
        s.mount.physical.boresight_rpy_rad,0,nomCam)
    local estMount=K.mount_params(S.add(nomLever,s.mount.estimated.lever_delta_m),
        s.mount.estimated.boresight_rpy_rad,0,nomCam)
    local benchTraj={
        {time_s=0,position_enu_m=frame.position,body_to_map_xyzw=frame.body_to_enu_xyzw},
        {time_s=1,position_enu_m=frame.position,body_to_map_xyzw=frame.body_to_enu_xyzw}
    }
    local normals={{1,0,0},{0,1,0},{0,0,1}}
    local trainPoints={{2,1,8},{-2,2,10},{3,-2,12},{-3,-1,7}}
    local valPoints={{1.5,-1.5,9},{-2.5,1.5,11}}
    local trainSamples,valSamples={},{}
    for _,n in ipairs(normals) do
        for _,sp in ipairs(trainPoints) do
            trainSamples[#trainSamples+1]={
                trajectory=benchTraj,sensor_point_m=sp,sensor_time_s=0.5,
                plane_point_enu_m=assert(K.georeference(benchTraj,physMount,sp,0.5)),
                plane_normal_enu=n
            }
        end
        for _,sp in ipairs(valPoints) do
            valSamples[#valSamples+1]={
                trajectory=benchTraj,sensor_point_m=sp,sensor_time_s=0.5,
                plane_point_enu_m=assert(K.georeference(benchTraj,physMount,sp,0.5)),
                plane_normal_enu=n
            }
        end
    end
    local result,reason=K.solve_extrinsics(trainSamples,valSamples,estMount,{true,true,true,true,true,true,false})
    if not result or not result.approved then
        tell(p,'Mount calibration failed: '..tostring(reason or 'check_threshold')..'.')
        return
    end
    local prevEst=copyMountAdj(s.mount.estimated)
    local prevRev,prevDisturbed=s.mount.revision,s.mount.disturbed
    s.mount.estimated={
        lever_delta_m=S.sub(result.mount.lever_arm_body_m,nomLever),
        boresight_rpy_rad={result.mount.boresight_rpy_rad[1],result.mount.boresight_rpy_rad[2],result.mount.boresight_rpy_rad[3]}
    }
    s.mount.revision=prevRev+1
    s.mount.disturbed=false
    if accountKey(p) and not persist(p,s) then
        s.mount.estimated=prevEst;s.mount.revision=prevRev;s.mount.disturbed=prevDisturbed
        tell(p,'Save failed; calibration not committed.')
        return
    end
    tell(p,string.format('Mount calibrated (rev %d, check RMSE %.3f m). Recollect affected views if needed.',
        s.mount.revision,result.validation_rmse_m))
end
local actions={lens=switchLens,pose=switchPose,start=start,capture=capture,status=status,deliver=deliver,auto=toggleAuto}
local function dispatch(p,handler,argument)
    if not valid(p) then return end
    -- Shared throttle for command and remote actions; handle tick rollover.
    local now=getTickCount()
    local previous=actionTimes[p]
    if previous and now>=previous and now-previous<400 then return end
    actionTimes[p]=now
    feedback[p]=nil
    if handler then handler(p,argument) end
    snapshot(p)
end
for _,action in ipairs({'start','capture','status','deliver','auto','lens','pose'}) do
    local handler=actions[action]
    addCommandHandler('gsa'..action,function(p) dispatch(p,handler) end)
end
addCommandHandler('gsarecollect',function(p,_,confirmation,extra)
    dispatch(p,recollect,extra==nil and confirmation or nil)
end)
addCommandHandler('gsanew',function(p,_,confirmation,extra)
    dispatch(p,newSurvey,extra==nil and confirmation or nil)
end)
addCommandHandler('gsafleet',function(p) dispatch(p,showFleet) end)
addCommandHandler('gsabuy',function(p,_,name,extra) dispatch(p,buyPlatform,extra==nil and name or nil) end)
addCommandHandler('gsacalibrate',function(p) dispatch(p,calibrateMount) end)
addEvent('gsa:surveyAction',true)
addEventHandler('gsa:surveyAction',resourceRoot,function(action)
    -- MTA's client is the authenticated sender, not an argument or source.
    if source~=resourceRoot or not client or type(action)~='string' then return end
    local handler=actions[action]
    if handler or action=='sync' then dispatch(client,handler) end
end,false)
local function reset(p,notify)
    sessions[p]=nil;actionTimes[p]=nil;feedback[p]=nil;auto[p]=nil;navTrackers[p]=nil;fleets[p]=nil
    if notify and valid(p) then snapshot(p) end
end
addEventHandler('onPlayerQuit',root,function() reset(source,false) end)
addEventHandler('onPlayerLogout',root,function() reset(source,true) end)
addEventHandler('onPlayerLogin',root,function() reset(source,true) end)
-- Death stops automatic acquisition; the contract and its observations survive.
addEventHandler('onPlayerWasted',root,function()
    local p=source
    if not sessions[p] then return end
    if auto[p] then auto[p]=nil;tell(p,'Acquisition interrupted: automatic capture stopped. Observations kept.') end
    snapshot(p)
end)
addEventHandler('onPlayerSpawn',root,function() if sessions[source] then snapshot(source) end end)
addEventHandler('onVehicleDamage',root,function(loss)
    if not isElement(source) or getElementType(source)~='vehicle' then return end
    if type(loss)~='number' or loss<60 then return end
    local p=getVehicleOccupant(source,0)
    if not valid(p) or not vehicleProfile(source) then return end
    local s=sessions[p]
    if not s or s.data.settled or not eligible(p,s) then return end
    s.mount=s.mount or newMount()
    local prevPhysical=copyMountAdj(s.mount.physical)
    local prevDisturbed,prevImpacts=s.mount.disturbed,s.mount.impact_count or 0
    local rig=K.new_rig('vehicle',{0,0,0},{0,0,0,1})
    rig.physical=K.mount_params(s.mount.physical.lever_delta_m,s.mount.physical.boresight_rpy_rad,0,{0,0,0,1})
    local dv=3+math.min(6,(loss-60)/40)
    if not K.apply_impact(rig,N.rng(s.mount.seed+prevImpacts+getTickCount()%10000),dv) then return end
    s.mount.physical={
        lever_delta_m={rig.physical.lever_arm_body_m[1],rig.physical.lever_arm_body_m[2],rig.physical.lever_arm_body_m[3]},
        boresight_rpy_rad={rig.physical.boresight_rpy_rad[1],rig.physical.boresight_rpy_rad[2],rig.physical.boresight_rpy_rad[3]}
    }
    s.mount.disturbed=true
    s.mount.impact_count=prevImpacts+1
    if accountKey(p) and not persist(p,s) then
        s.mount.physical=prevPhysical;s.mount.disturbed=prevDisturbed;s.mount.impact_count=prevImpacts
        tell(p,'Save failed; impact mount shift discarded.')
        return
    end
    tell(p,'Arnaldo: That hit shifted the training camera mount. Stop inside the training area and run /gsacalibrate before taking more photos. Retake affected views.')
    snapshot(p)
end)

-- Sample current platform at 5 Hz; never recreate a missed image at an old pose.
setTimer(function()
    local sampleMs=getTickCount()%4294967296
    for p,session in pairs(sessions) do
        if valid(p) and not session.data.settled and session.data.pose_source=='gnss_imu'
            and not isPedDead(p) and eligible(p,session) then
            local frame=platformFrame(p)
            if frame and inTrainingArea(S.to_engine(frame.position),session) then
                local vx,vy,vz=getElementVelocity(frame.key)
                if type(vx)=='number' and type(vy)=='number' and type(vz)=='number' then
                    stepTracker(p,session,frame,{vx*50,vy*50,vz*50},sampleMs)
                end
            end
        end
    end
    for p,track in pairs(auto) do
        local session=sessions[p]
        if not valid(p) or not session or session.data.settled or #session.data.observations>=F.observation_limit then
            auto[p]=nil
            if valid(p) then snapshot(p) end
        else
            local frame=eligible(p,session) and platformFrame(p) or nil
            if not frame or not inTrainingArea(S.to_engine(frame.position),session) then
                track.previous=nil;track.distance=0
            else
                local trigger=P.step(track,{position=frame.position,time_ms=getTickCount(),key=frame.key},P.profiles[frame.profile].spacing)
                if trigger then capture(p,true,frame);snapshot(p) end
            end
        end
    end
end,200,0)
