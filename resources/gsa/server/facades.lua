-- Server-owned synthetic MMS contracts. No remotely triggered coordinates or rewards.
-- Existing world geometry is not queried: contracts use virtual targets.
local F,S,J,P,Q,K,C,N,L,B=GSA.facades,GSA.science,GSA.codec,GSA.platform,GSA.quality,GSA.contracts,GSA.career,GSA.navigation,GSA.lidar,GSA.calibration
local H,V,G=GSA.hazard,GSA.pavement,GSA.ppk
local sessions={}
local scans={}
local calibrationOf
local qcCache={}
local mounts={}
local calibrations={}
local careers={}
local actionTimes={}
local feedback={}
local auto={}
local navs={}
local hazards={}
local hazardCheck
local function tell(p,msg) feedback[p]=msg;outputChatBox('[GSA MMS] '..msg,p,180,230,255) end
local function valid(p) return isElement(p) and getElementType(p)=='player' end
local function accountKey(p)
    local a=getPlayerAccount(p)
    if not a or isGuestAccount(a) then return nil end
    return a
end
local careerKey='gsa.career.v1'
-- The training key predates the catalog and is kept for existing saves.
local function saveKey(id)
    return id==K.training and 'gsa.facade.training.v1' or ('gsa.contract.'..id..'.v1')
end
local function contractOf(s) return K.get(s.data.contract_id) end
-- LiDAR contracts (point clouds and calibration) keep raw returns; the rest
-- keep camera observations.
local function pointcloud(contract)
    return contract.product=='pointcloud' or contract.product=='calibration' or contract.product=='pavement'
end
local function calibrating(contract) return contract.product=='calibration' end
-- Contracts without a correction network: autonomous live fixes, a raw
-- navigation log and PPK processing against the player's base.
local function ppk(contract) return contract.gnss=='autonomous' end
local function ppkDeliver(d,refs,calibration)
    if d.settled then return {status='already_settled',payment=d.payment} end
    if not d.raw then return L.deliver(d,refs,calibration) end
    local view=G.session(d,d.base)
    local q=L.deliver(view,refs,calibration)
    d.settled,d.payment,d.stars=view.settled,view.payment,view.stars
    return q
end
local function paving(contract) return contract.product=='pavement' end
local function service(contract)
    if calibrating(contract) then return {restore=L.restore,deliver=B.deliver} end
    if paving(contract) then return {restore=L.restore,deliver=V.deliver} end
    if ppk(contract) then return {restore=L.restore,deliver=ppkDeliver} end
    return pointcloud(contract) and L or F
end
local function panelPosition(s,panel)
    local o=panel.offset
    return {s.anchor[1]+o[1],s.anchor[2]+o[2],s.anchor[3]+o[3]}
end
-- The survey mark for the GNSS base, on the ground (engine coordinates).
local function markPosition(s)
    local o=contractOf(s).base_mark
    return {s.anchor[1]+o[1],s.anchor[2]+o[2],s.anchor[3]+o[3]}
end
local function refs(s)
    local out={}
    local contract=contractOf(s)
    for _,panel in ipairs(contract.panels) do out[panel.id]=S.from_engine(panelPosition(s,panel)) end
    for _,q in ipairs(contract.squares or {}) do out[q.id]=S.from_engine(panelPosition(s,q)) end
    return out
end
-- Virtual obstructions, separate from GTA collision data.
local function occluders(s)
    local a=S.from_engine(s.anchor)
    local out={}
    for _,b in ipairs(contractOf(s).obstructions) do
        out[#out+1]={min=S.add(a,b.min),max=S.add(a,b.max)}
    end
    return out
end
local function playerFrame(p)
    local x,y,z=getElementPosition(p)
    return {x,y,z+1}
end
local function platformFrame(p)
    local vehicle=getPedOccupiedVehicle(p)
    if vehicle then
        if getVehicleOccupant(vehicle,0)~=p then return nil,'driver_required' end
        local kind=getVehicleType(vehicle)
        local profile=kind=='BMX' and 'bicycle' or (kind=='Automobile' and 'car' or nil)
        if not profile then return nil,'unsupported_vehicle' end
        local x,y,z=getElementPosition(vehicle)
        local rx,ry,rz=getElementRotation(vehicle,'ZXY')
        local position=S.from_engine({x,y,z})
        local pose,err=P.vehicle_pose(position,rx,ry,rz,P.profiles[profile])
        if not pose then return nil,err end
        return {position=position,pose=pose,profile=profile,key=vehicle,rotation={rx,ry,rz},
            axes=P.vehicle_axes(rx,ry,rz)}
    end
    local x,y,z=getElementPosition(p)
    local position=S.from_engine({x,y,z})
    return {position=position,pose=P.pose(position,0,P.profiles.handheld),profile='handheld',key=p}
end
local function eligible(p,s)
    return getElementDimension(p)==s.dimension and getElementInterior(p)==s.interior
end

-- Integrated navigation (contracts with navigation='integrated').
-- Synthetic sensors read engine truth here only; the filter sees measurements.
local function integrated(s) return s~=nil and contractOf(s).navigation=='integrated' end
local function inOutage(s,position)
    local pos=S.to_engine(position)
    local e,n=pos[1]-s.anchor[1],pos[2]-s.anchor[2]
    for _,o in ipairs(contractOf(s).gnss_outages or {}) do
        if e>=o.min[1] and e<=o.max[1] and n>=o.min[2] and n<=o.max[2] then return true end
    end
    return false
end
local function navStep(p,s,frame,nowMs)
    local nav=navs[p]
    if not nav or nav.key~=frame.key then
        nav=N.sensor(nowMs+7919);nav.key=frame.key
        navs[p]=nav
    end
    local vx,vy,vz=getElementVelocity(frame.key)
    if type(vx)~='number' or type(vy)~='number' or type(vz)~='number' then navs[p]=nil;return end
    N.sense(nav,nowMs/1000,{vx*50,vy*50,vz*50},frame.axes,frame.position,inOutage(s,frame.position),
        ppk(contractOf(s)) and G.rover(nowMs/1000) or nil)
end
-- Camera pose from the estimated position with the (ideal) platform attitude.
local function estimatedPose(p,frame,nowMs)
    local nav=navs[p]
    if not nav or nav.key~=frame.key or not nav.filter then return nil,'navigation_initializing' end
    local estimate=N.at(nav.filter,nowMs/1000)
    local position=N.position(estimate)
    local pose
    if frame.rotation then
        local r=frame.rotation
        pose=P.vehicle_pose(position,r[1],r[2],r[3],P.profiles[frame.profile])
    else pose=P.pose(position,0,P.profiles.handheld) end
    return pose,N.sigma_3d(estimate)
end
local saveWarned={}
local function persist(p,s)
    local a=accountKey(p)
    if not a then return false end
    local raw=J.encode(s)
    local ok=setAccountData(a,saveKey(s.data.contract_id),raw)
    -- Account data has no documented size limit: say so once if a save fails.
    if not ok and saveWarned[p]~=s and valid(p) then
        saveWarned[p]=s
        outputChatBox(string.format('[GSA MMS] Could not save %s (%d KB). Progress is kept only until you leave.',
            K.get(s.data.contract_id).title,math.ceil(#raw/1024)),p,255,190,90)
    end
    if ok and saveWarned[p]==s then saveWarned[p]=nil end
    return ok
end
local function readContract(a,id)
    local raw=a and getAccountData(a,saveKey(id))
    if not raw or raw==false then return nil end
    local ok,stored=pcall(J.decode,raw)
    if not ok or type(stored)~='table' or type(stored.anchor)~='table' or type(stored.anchor[1])~='number'
        or type(stored.anchor[2])~='number' or type(stored.anchor[3])~='number'
        or type(stored.dimension)~='number' or type(stored.interior)~='number' then
        return false,'Saved contract is invalid; not overwritten.'
    end
    local loaded,data=pcall(function() return service(K.get(id)).restore(J.encode(stored.data)) end)
    if not loaded or data.contract_id~=id then return false,'Saved observations invalid; not overwritten.' end
    stored.data=data
    return stored
end
-- Career: loaded once per login. The ledger is reconciled with settled
-- contract saves, so an interrupted delivery is credited on the next load.
local function career(p)
    if careers[p] then return careers[p] end
    local a=accountKey(p)
    local raw=a and getAccountData(a,careerKey)
    local profile
    if raw and raw~=false then
        local ok,restored=pcall(C.restore,raw)
        if not ok then
            tell(p,'Saved career is invalid; not overwritten. Progress is not saved this session.')
            profile=C.new();profile.readonly=true
        else profile=restored end
    else profile=C.new() end
    if a then
        for _,contract in ipairs(K.catalog) do
            local stored=readContract(a,contract.id)
            if stored and stored.data.settled then C.credit(profile,contract.id,stored.data.payment,stored.data.stars) end
        end
    end
    careers[p]=profile
    return profile
end
local function saveCareer(p,profile)
    local a=accountKey(p)
    if not a or profile.readonly then return false end
    local copy={schema_version=profile.schema_version,active=profile.active,
        delivered=profile.delivered,purchases=profile.purchases,calm=profile.calm}
    return setAccountData(a,careerKey,J.encode(copy))
end
-- Physical profiler mounting: server-only truth, never sent to clients. Each
-- unit differs from nominal by fixed magnitudes with random signs; the sensor
-- clock lag is whole milliseconds.
local truthKey='gsa.truth.profiler.v1'
local mountError={math.rad(0.3),math.rad(0.4),math.rad(0.3),0.05,0.010}
local function physicalMount(p)
    if mounts[p] then return mounts[p] end
    local a=accountKey(p)
    local raw=a and getAccountData(a,truthKey)
    local theta
    if raw and raw~=false then
        local ok,d=pcall(J.decode,raw)
        if ok and type(d)=='table' and #d==5 then
            theta=d
            for i=1,5 do if type(d[i])~='number' or d[i]~=d[i] or math.abs(d[i])>1 then theta=nil end end
        end
    end
    if not theta then
        local g=N.rng(getTickCount()+65537)
        theta={}
        for i=1,5 do theta[i]=mountError[i]*(g.uniform()<0.5 and -1 or 1) end
        if a then setAccountData(a,truthKey,J.encode(theta)) end
    end
    local lag=math.floor(theta[5]*1000+0.5)
    theta[5]=lag/1000
    mounts[p]={mount=B.mount(theta,'physical'),lag_ms=lag}
    return mounts[p]
end
-- Estimated calibration: re-derived from the settled calibration contract's
-- raw record (never stored separately), cached per login. Nil means nominal.
local calibrationContract
for _,c in ipairs(K.catalog) do if c.product=='calibration' then calibrationContract=c;break end end
calibrationOf=function(p)
    if calibrations[p]~=nil then return calibrations[p] or nil end
    local cal=false
    local a=accountKey(p)
    local stored=a and calibrationContract and readContract(a,calibrationContract.id)
    if stored and stored.data.settled then
        local q=B.evaluate(stored.data,refs(stored))
        if q.status=='approved' then cal=B.mount(q.estimate,'field-v1') end
    end
    calibrations[p]=cal
    return cal or nil
end
local function atSite(p,contract)
    if not contract.site then return true end
    if getElementDimension(p)~=0 or getElementInterior(p)~=0 then return false end
    local x,y=getElementPosition(p)
    return (x-contract.site.x)^2+(y-contract.site.y)^2<=contract.site.radius^2
end
local function start(p)
    if not valid(p) then return end
    local profile=career(p)
    local contract=K.get(profile.active)
    if sessions[p] and sessions[p].data.contract_id==contract.id then tell(p,contract.title..' already active.');return end
    local a=accountKey(p)
    local stored,err=readContract(a,contract.id)
    if stored==false then tell(p,err);return end
    if stored then
        sessions[p]=stored
        tell(p,'Restored '..contract.title..'. /gsastatus shows progress.');return
    end
    if not atSite(p,contract) then
        tell(p,'Travel to '..contract.site.name..' (map blip), then start the survey.');return
    end
    local pos=playerFrame(p)
    sessions[p]={anchor={pos[1],pos[2],pos[3]-1},dimension=getElementDimension(p),
        interior=getElementInterior(p),data=pointcloud(contract) and L.new(contract.id) or F.new(true,contract.id)}
    if contract.training then
        tell(p,'Synthetic camera training: three virtual targets 12 m north. Move east/west at least 2 m between captures. /gsacapture, /gsastatus, /gsadeliver.')
    else
        tell(p,contract.title..': '..contract.brief..' Panels are placed relative to where you stand now.')
    end
    if not a then tell(p,'Guest session: no durable save or payment. Log in before starting for persistence.') end
end
local toggleScan
local function capture(p,quiet,frame)
    if not valid(p) then return end
    local s=sessions[p]
    if not s or not eligible(p,s) then tell(p,'Start the contract in the same interior/dimension.');return end
    if pointcloud(contractOf(s)) then toggleScan(p);return end
    if s.data.settled then tell(p,'Already delivered.');return end
    -- An interruption cancels new exposures only; committed observations stay.
    if isPedDead(p) then if not quiet then tell(p,'Acquisition interrupted. Respawn to continue.') end;return end
    if not frame then
        local err
        frame,err=platformFrame(p)
        if not frame then if not quiet then tell(p,err) end;return end
    end
    local contract=contractOf(s)
    local profile=career(p)
    if not C.may_use(profile,contract,frame.profile) then
        if not quiet then tell(p,'No '..K.item[frame.profile].name..' owned. Buy it on the contract board.') end;return
    end
    if not C.may_use(profile,contract,s.data.lens) then
        if not quiet then tell(p,'Wide lens not owned. Press the lens key to return to standard.') end;return
    end
    local pos=S.to_engine(frame.position)
    if math.abs(pos[1]-s.anchor[1])>30 or math.abs(pos[2]-s.anchor[2])>30 then
        if not quiet then tell(p,'Return to the survey area.') end;return
    end
    local holding,event=hazardCheck(p,s,true)
    if holding then
        if not quiet and not event then tell(p,string.format('Hazard hold: %d s left.',H.remaining_s(hazards[p].state,getTickCount()))) end
        return
    end
    local pose=frame.pose
    local recorded,sigma=pose,nil
    if contract.navigation=='integrated' then
        local function refuse(msg) if quiet then feedback[p]=msg else tell(p,msg) end end
        if not C.may_use(profile,contract,'nav-unit') then
            refuse('No '..K.item['nav-unit'].name..' owned. Buy it on the contract board.');return
        end
        local estimated,why=estimatedPose(p,frame,getTickCount())
        if not estimated then refuse('Navigation initializing: wait for a GNSS fix.');return end
        sigma=why
        if sigma>contract.max_pose_sigma_m then
            refuse(string.format('Pose uncertainty %.2f m exceeds %.2f m; regain GNSS before capturing.',sigma,contract.max_pose_sigma_m));return
        end
        recorded=estimated
    end
    -- Acquisition projects with the true pose; the record keeps the estimated one.
    local origin=recorded.origin
    local targets=refs(s);local count=0
    local vx,vy,vz=getElementVelocity(frame.key)
    if type(vx)~='number' or type(vy)~='number' or type(vz)~='number' then
        if not quiet then tell(p,'Velocity unavailable; no exposure.') end;return
    end
    local velocity={vx*50,vy*50,vz*50}
    local boxes=occluders(s);local rejected={}
    local sampleMs=getTickCount()%4294967296
    local lens=F.lenses[s.data.lens]
    local camera={calibration_id=s.data.lens,sample_ms=sampleMs,exposure_s=Q.exposure_s,
        platform=frame.profile,pose_source=sigma and 'integrated' or 'ideal',position_sigma_m=sigma}
    -- Synthetic acquisition projects truth only here. Ideal estimated pose is explicitly labelled.
    for _,panel in ipairs(contract.panels) do
        local id=panel.id
        local image,reason=Q.capture(lens.intrinsics,pose,targets[id],velocity,boxes,Q.normals[panel.facing])
        if image then
            local o={id='capture-'..(#s.data.observations+1),feature_id=id,pixel=image.pixel,
                origin=origin,heading=recorded.heading,camera_to_enu_xyzw=recorded.camera_to_enu_xyzw,
                tick=math.floor(sampleMs%2147483648*0.06),camera=camera,
                qualified=true,cells=image.cells,blur_px=image.blur_px}
            local ok,why=F.acquire(s.data,o);if ok then count=count+1 else rejected[why]=true end
        else rejected[reason or 'invalid_exposure']=true end
    end
    if count>0 then persist(p,s) end
    local reasons={};for reason in pairs(rejected) do reasons[#reasons+1]=reason end;table.sort(reasons)
    local message=string.format('%s: %d accepted. %s',frame.profile,count,table.concat(reasons,', '))
    if quiet then feedback[p]=message else tell(p,message) end
end
-- SCI-04 quote for an approved, undelivered product.
local function tellQuote(p,q)
    local x=q.settlement
    if x then tell(p,string.format('Quote: %d stars, %d Coords (quality margin %.2f).',x.stars,x.payment,x.quality_margin)) end
end
local function status(p)
    if not valid(p) then return end
    local s=sessions[p];if not s then tell(p,'Use /gsastart.');return end
    local contract=contractOf(s)
    if calibrating(contract) then
        local q=B.evaluate(s.data,refs(s))
        tell(p,string.format('%s: %d returns in %d passes; QC %s%s',contract.title,s.data.returns,q.passes,
            q.status,q.reason and ' ('..q.reason..')' or ''))
        if q.weak and #q.weak>0 then tell(p,'Not separable: '..table.concat(q.weak,', ')..'. Drive a pass at a different speed.') end
        if q.estimate then
            local e=q.estimate
            tell(p,string.format('Estimate: roll %.3f, pitch %.3f, yaw %.3f deg; lever %+.1f cm; time offset %+.1f ms',
                math.deg(e[1]),math.deg(e[2]),math.deg(e[3]),e[4]*100,e[5]*1000))
        end
        tellQuote(p,q)
        if q.heldout_rmse_m then tell(p,string.format('Held-out pass RMSE %.3f m (nominal %.3f m)',q.heldout_rmse_m,q.nominal_heldout_rmse_m)) end
        return
    end
    if paving(contract) then
        local cal=calibrationOf(p)
        local product=L.process(s.data,cal);local q=V.evaluate(product,refs(s))
        tell(p,'Calibration: '..product.calibration_id)
        tellQuote(p,q)
        tell(p,string.format('%s: %d returns in %d lines; QC %s%s',contract.title,product.returns,product.lines,
            q.status,q.reason and ' ('..q.reason..')' or ''))
        for _,r in ipairs(q.squares or {}) do
            tell(p,string.format('  %s: %d returns, %s line spacing, %s',r.id,r.returns,
                r.line_spacing_m and string.format('%.2f m',r.line_spacing_m) or 'no',
                r.detected and string.format('pit %.1f cm deep',r.depth_m*100) or 'no defect'))
        end
        return
    end
    if pointcloud(contract) then
        local cal=calibrationOf(p)
        local product=L.process(s.data,cal);local q=L.evaluate(product,refs(s))
        tell(p,'Calibration: '..product.calibration_id)
        tellQuote(p,q)
        tell(p,string.format('%s: %d returns in %d lines (%d scheduled, %d dropped); QC %s%s',contract.title,
            product.returns,product.lines,product.scheduled,product.dropped,q.status,q.reason and ' ('..q.reason..')' or ''))
        tell(p,string.format('Covered %d/%d m2 at %d+ returns/m2; mean density %.1f/m2%s',q.covered_area_m2,q.required_area_m2,
            contract.min_density_per_m2,q.mean_density,q.plane_rmse_m and string.format('; plane RMSE %.3f m',q.plane_rmse_m) or ''))
        if contract.max_pose_sigma_m and q.uncertain then
            tell(p,string.format('%d returns unusable: pose uncertainty above %.2f m',q.uncertain,contract.max_pose_sigma_m))
        end
        if ppk(contract) then
            local b=s.data.base
            if not b then tell(p,'PPK: no base logging. Set it up on the survey mark (/gsabase) before your passes.')
            elseif s.data.raw then
                local view,stats=G.session(s.data,b)
                tell(p,string.format('PPK: base logging %d s; %d fixes corrected, %d left autonomous (before the base or after its last epoch)',
                    math.floor((b.last_ms-b.start_ms)/1000),stats.paired,stats.unpaired))
                local post=L.evaluate(L.process(view,cal),refs(s))
                tellQuote(p,post)
                tell(p,string.format('After PPK: QC %s%s; covered %d/%d m2; %d returns unusable',post.status,
                    post.reason and ' ('..post.reason..')' or '',post.covered_area_m2 or 0,post.required_area_m2 or 0,post.uncertain or 0))
            end
        end
        if contract.max_strip_spread_m and q.overlap_panels then
            tell(p,string.format('Strip agreement on %d panels (need %d): %s (limit %.3f m)',q.overlap_panels,contract.min_overlap_panels,
                q.strip_spread_m and string.format('%.3f m RMS',q.strip_spread_m) or 'none',contract.max_strip_spread_m))
        end
        return
    end
    local product=F.process(s.data);local q=F.evaluate(product,refs(s))
    tell(p,string.format('%s: reconstructed %d/%d features; QC %s; missing: %s',contract.title,#product.points,#contract.ids,q.status,table.concat(product.missing,', ')))
    if q.rmse_m then tell(p,string.format('Independent synthetic RMSE %.3f m',q.rmse_m)) end
    tellQuote(p,q)
    if product.coverage_required then tell(p,string.format('Sampled area: %d/%d m2 (%.0f%%)',product.covered_area_m2,product.required_area_m2,100*product.area_coverage)) end
    tell(p,string.format('Survey anchor: %.1f %.1f %.1f; ledger: %d Coords',s.anchor[1],s.anchor[2],s.anchor[3],s.data.payment))
end
local function deliver(p)
    if not valid(p) then return end
    local s=sessions[p];if not s or not eligible(p,s) then tell(p,'Use /gsastart in the survey area.');return end
    if not accountKey(p) then tell(p,'Log in and restart the contract to settle durably.');return end
    local contract=contractOf(s)
    if scans[p] then tell(p,'Stop the profiler before delivering.');return end
    -- Point clouds settle with the current estimated calibration.
    local q=service(contract).deliver(s.data,refs(s),calibrationOf(p))
    if q.status=='approved' then
        if not persist(p,s) then
            s.data.settled=false;s.data.payment=0;s.data.stars=nil;tell(p,'Save failed; no payment committed.');return
        end
        local profile=career(p)
        C.credit(profile,contract.id,s.data.payment,s.data.stars)
        if calibrating(contract) then calibrations[p]=nil;qcCache[p]=nil end
        -- If this save fails, the settled contract is credited again on the next load.
        saveCareer(p,profile)
        if contract.training then tell(p,string.format('Delivered, %d stars. Training ledger: %d Coords (not GTA cash).',s.data.stars,s.data.payment))
        else tell(p,string.format('Delivered %s, %d stars: +%d of %d Coords. Balance %d Coords.',contract.title,s.data.stars,
            s.data.payment,contract.payment,C.balance(profile))) end
        if calibrating(contract) then tell(p,'Profiler calibration field-v1 now applies to every point cloud you process.') end
    else tell(p,q.status..(q.reason and ': '..q.reason or '')..'; use /gsastatus.') end
end
local function accept(p,id)
    local profile=career(p)
    local contract=type(id)=='string' and K.get(id)
    if not contract then tell(p,'Unknown contract.');return end
    local ok,why=C.select(profile,id)
    if not ok then tell(p,'Locked: '..why..'.');return end
    saveCareer(p,profile)
    if sessions[p] and sessions[p].data.contract_id~=id then
        -- Observations are saved per capture; raw LiDAR lines on stopping.
        if scans[p] then toggleScan(p) end
        sessions[p]=nil;auto[p]=nil;navs[p]=nil
    end
    tell(p,'Accepted '..contract.title..' ('..contract.payment..' Coords). '..contract.brief)
    start(p)
end
local function buy(p,item)
    local profile=career(p)
    if not accountKey(p) or profile.readonly then tell(p,'Log in to buy equipment.');return end
    local entry=type(item)=='string' and K.item[item]
    if not entry then tell(p,'Unknown item.');return end
    local ok,why=C.buy(profile,item)
    if not ok then tell(p,entry.name..': '..why:gsub('_',' ')..'.');return end
    if not saveCareer(p,profile) then
        table.remove(profile.purchases)
        tell(p,'Save failed; purchase cancelled.');return
    end
    tell(p,string.format('Bought %s for %d Coords. Balance %d Coords.',entry.name,entry.price,C.balance(profile)))
end

-- Point-cloud view: QC is cached per raw-record revision; points are a LOD subset.
local function lidarQC(p,session)
    local d=session.data
    local cal=calibrationOf(p)
    local key=d.returns..':'..#d.lines..':'..#d.trajectory..':'..tostring(d.settled)..':'..(cal and cal.id or 'nominal')
    local post=ppk(contractOf(session)) and d.raw~=nil and not scans[p]
    if post and d.base then
        -- Base epochs past the last sample change nothing.
        local last=d.trajectory[#d.trajectory][1]+G.base_period_ms
        key=key..':'..d.base.start_ms..':'..math.min(d.base.last_ms,last)
    end
    key=key..(post and ':ppk' or '')
    local cached=qcCache[p]
    if cached and cached.data==d and cached.key==key then return cached.product,cached.q end
    local product,q
    if calibrating(contractOf(session)) then
        -- The solve is too heavy for every 1 s snapshot while scanning.
        if scans[p] then return {points={},unreferenced=0},{status='pending',reason='scanning'} end
        product=L.process(d);q=B.evaluate(d,refs(session))
    elseif paving(contractOf(session)) then
        product=L.process(d,cal);q=V.evaluate(product,refs(session))
    elseif post then
        -- PPK is post-processing: it runs once the profiler is off.
        local view,stats=G.session(d,d.base)
        product=L.process(view,cal);q=L.evaluate(product,refs(session))
        q.ppk=stats
    else
        product=L.process(d,cal);q=L.evaluate(product,refs(session))
    end
    qcCache[p]={data=d,key=key,product=product,q=q}
    return product,q
end
local function full(d)
    return d.returns>=L.limits.returns or #d.lines>=L.limits.lines or #d.trajectory>=L.limits.trajectory
end
local function obstructionView(session,contract)
    local out,A={},session.anchor
    for _,o in ipairs(contract.obstructions) do
        out[#out+1]={min={A[1]+o.min[1],A[2]+o.min[2],A[3]+o.min[3]},max={A[1]+o.max[1],A[2]+o.max[2],A[3]+o.max[3]}}
    end
    return out
end
-- Navigation mode, pose uncertainty and outage zones for integrated contracts.
local function navView(p,session,profile,contract,view)
    local nav=navs[p]
    local mode='initializing'
    if not C.may_use(profile,contract,'nav-unit') then mode='no_unit'
    elseif nav and nav.filter then mode=nav.outage and 'dead_reckoning' or 'gnss' end
    view.nav={mode=mode,sigma_m=nav and nav.filter and N.sigma_3d(nav.filter) or nil,
        limit_m=contract.max_pose_sigma_m}
    view.outages={}
    if ppk(contract) and mode=='gnss' then view.nav.mode='autonomous' end
    for _,o in ipairs(contract.gnss_outages or {}) do
        view.outages[#view.outages+1]={x1=session.anchor[1]+o.min[1],y1=session.anchor[2]+o.min[2],
            x2=session.anchor[1]+o.max[1],y2=session.anchor[2]+o.max[2],z=session.anchor[3]}
    end
end
-- Hazard state for the HUD: the zone, the hold countdown and the variant.
local function hazardView(p,session,contract,view)
    local hazard=contract.hazard
    if not hazard then return end
    local h=hazards[p]
    local state=h and h.session==session and h.state or H.new()
    local A=session.anchor
    view.hazard={text=hazard.text,phase=state.phase,remaining=H.remaining_s(state,getTickCount()),
        x1=A[1]+hazard.zone.min[1],y1=A[2]+hazard.zone.min[2],x2=A[1]+hazard.zone.max[1],y2=A[2]+hazard.zone.max[2],z=A[3]}
end
local function lidarView(p,session,profile,view)
    local contract=contractOf(session)
    local d=session.data
    local product,q=lidarQC(p,session)
    view.contract={id=contract.id,title=contract.title,training=false}
    hazardView(p,session,contract,view)
    view.anchor=session.anchor;view.dimension=session.dimension;view.interior=session.interior
    view.status=q.status;view.reason=q.reason;view.rmse=q.plane_rmse_m
    view.coverage=q.area_coverage;view.coverage_required=true
    view.area_m2=q.covered_area_m2;view.required_area_m2=q.required_area_m2
    view.settled=d.settled;view.payment=d.payment;view.stars=d.stars
    view.quote=not d.settled and q.settlement or nil
    view.calibration_id=product.calibration_id
    local cal=calibrating(contract)
    if cal then
        view.rmse=q.heldout_rmse_m
        view.calibration={passes=B.passes(d),min_passes=B.min_passes,weak=q.weak,nominal_rmse=q.nominal_heldout_rmse_m,
            limit=B.max_heldout_rmse_m}
    end
    local pave=paving(contract)
    if pave then
        view.rmse=q.depth_rmse_m;view.coverage=q.coverage;view.coverage_required=nil
        view.area_m2=q.covered;view.required_area_m2=q.required
        view.pavement={max_line_spacing=contract.max_line_spacing_m,min_returns=contract.min_square_returns,
            missed=q.missed and #q.missed or 0,false_defects=q.false_defects and #q.false_defects or 0}
    end
    if contract.fog then view.fog={visibility_m=contract.fog.visibility_m} end
    view.wasted=isPedDead(p)==true
    local frame=platformFrame(p);view.platform=frame and frame.profile or 'unavailable'
    view.lidar={scanning=scans[p]~=nil,owned=C.may_use(profile,contract,'profiler'),
        returns=d.returns,lines=#d.lines,scheduled=d.scheduled,dropped=d.dropped,capacity=L.limits.returns,
        full=full(d),unreferenced=product.unreferenced,
        density=q.mean_density,min_density=contract.min_density_per_m2,speed_hint=contract.max_speed_hint_mps,
        line_hz=math.floor(1000/L.profiler.line_period_ms),uncertain=q.uncertain,
        strip_spread=q.strip_spread_m,max_strip_spread=contract.max_strip_spread_m,
        overlap_panels=q.overlap_panels,min_overlap_panels=contract.min_overlap_panels}
    if integrated(session) then navView(p,session,profile,contract,view) end
    if ppk(contract) then
        local m=markPosition(session)
        view.ppk={x=m[1],y=m[2],z=m[3],owned=C.may_use(profile,contract,'gnss-base'),base=d.base~=nil,
            logging_s=d.base and math.floor((d.base.last_ms-d.base.start_ms)/1000) or nil,
            processed=q.ppk~=nil,paired=q.ppk and q.ppk.paired,unpaired=q.ppk and q.ppk.unpaired}
    end
    view.points={}
    for i,point in ipairs(L.lod(product.points,150)) do
        local e=S.to_engine(point.enu_m)
        view.points[i]={e[1],e[2],e[3],point.intensity}
    end
    view.obstructions=obstructionView(session,contract)
    view.targets={}
    local controls=0
    for i,panel in ipairs(contract.panels) do
        local at=panelPosition(session,panel)
        if cal then
            -- Control planes: complete once enough fitted returns lie on them.
            local count=q.counts and q.counts[panel.id] or 0
            local complete=count>=20
            if complete then controls=controls+1 end
            view.targets[i]={id=panel.id,x=at[1],y=at[2],z=at[3],facing=panel.facing,count=count,complete=complete,
                cells=complete and {1,2,3,4} or {},density=count}
        else
            local counts=q.cell_density and q.cell_density[panel.id] or {0,0,0,0}
            local cells=q.covered_cells and q.covered_cells[panel.id] or {}
            view.targets[i]={id=panel.id,x=at[1],y=at[2],z=at[3],facing=panel.facing,material=panel.material,
                count=counts[1]+counts[2]+counts[3]+counts[4],complete=#cells==4,cells=cells,
                density=math.min(counts[1],counts[2],counts[3],counts[4])}
        end
    end
    if cal then view.coverage=controls/#contract.panels;view.area_m2=controls;view.required_area_m2=#contract.panels end
    -- Squares: the measured inventory only (detected and depth), never the reference pits.
    for i,sq in ipairs(contract.squares or {}) do
        local r=q.squares and q.squares[i] or {returns=0,lines=0}
        view.targets[#view.targets+1]={id=sq.id,kind='square',size=sq.size,
            x=session.anchor[1]+sq.offset[1],y=session.anchor[2]+sq.offset[2],z=session.anchor[3]+sq.offset[3],
            count=r.returns,lines=r.lines,spacing=r.line_spacing_m,complete=r.covered==true,
            detected=r.detected,depth=r.depth_m,cells={}}
    end
end
-- Only a presentation projection is sent; no observations, account IDs or payment inputs.
local function snapshot(p)
    local session=sessions[p]
    local profile=career(p)
    local view={active=session~=nil,message=feedback[p] or '',can_save=accountKey(p)~=nil}
    view.balance=C.balance(profile)
    view.calm=profile.calm==true
    view.board={}
    for _,c in ipairs(K.catalog) do
        local _,missing=C.available(profile,c)
        view.board[#view.board+1]={id=c.id,title=c.title,payment=c.payment,status=C.status(profile,c),
            stars=profile.delivered[c.id] and profile.delivered[c.id].stars or nil,
            requires=missing and K.get(missing).title or nil,site=c.site and c.site.name or 'Anywhere',brief=c.brief}
    end
    view.shop={}
    for _,e in ipairs(K.equipment) do
        view.shop[#view.shop+1]={id=e.id,name=e.name,price=e.price,owned=C.owns(profile,e.id)}
    end
    local selected=K.get(profile.active)
    view.contract={id=selected.id,title=selected.title,training=selected.training==true}
    if selected.site and not session then
        view.site={x=selected.site.x,y=selected.site.y,radius=selected.site.radius,name=selected.site.name}
    end
    if session and pointcloud(contractOf(session)) then
        lidarView(p,session,profile,view)
    elseif session then
        local contract=contractOf(session)
        local product=F.process(session.data)
        local q=F.evaluate(product,refs(session))
        local complete,counts={},{}
        for _,point in ipairs(product.points) do complete[point.feature_id]=true end
        for _,o in ipairs(session.data.observations) do
            if o.qualified then counts[o.feature_id]=(counts[o.feature_id] or 0)+1 end
        end
        view.contract={id=contract.id,title=contract.title,training=contract.training==true}
        hazardView(p,session,contract,view)
        view.anchor=session.anchor;view.dimension=session.dimension;view.interior=session.interior
        view.total=#session.data.observations;view.reconstructed=#product.points;view.features=#contract.ids
        view.status=q.status;view.rmse=q.rmse_m;view.reason=q.reason
        view.coverage=product.area_coverage;view.coverage_required=product.coverage_required
        view.area_m2=product.covered_area_m2;view.required_area_m2=product.required_area_m2
        view.settled=session.data.settled;view.payment=session.data.payment;view.stars=session.data.stars
        view.quote=not session.data.settled and q.settlement or nil
        view.lens=F.lenses[session.data.lens].name
        view.auto=auto[p]~=nil
        view.wasted=isPedDead(p)==true
        local frame=platformFrame(p);view.platform=frame and frame.profile or 'unavailable'
        if integrated(session) then navView(p,session,profile,contract,view) end
        view.obstructions=obstructionView(session,contract)
        view.targets={}
        for i,panel in ipairs(contract.panels) do
            local at=panelPosition(session,panel)
            view.targets[i]={id=panel.id,x=at[1],y=at[2],z=at[3],facing=panel.facing,
                count=counts[panel.id] or 0,complete=complete[panel.id]==true,
                cells=product.covered_cells[panel.id]}
        end
    end
    triggerClientEvent(p,'gsa:surveySnapshot',resourceRoot,view)
end
-- LiDAR profiler. Lines are due in physical time and scanned at the truth pose
-- interpolated between 5 Hz samples; the record keeps the estimated trajectory.
local discards={}
local function stopScan(p,message)
    local s=sessions[p]
    scans[p]=nil
    if s then persist(p,s) end
    if message and valid(p) then tell(p,message) end
end
-- Hazards act on acquisition only: they stop it, refuse it during the hold,
-- and never touch observations or QC. Returns whether acquisition is held.
hazardCheck=function(p,s,acquiring)
    local contract=contractOf(s)
    if not contract.hazard or s.data.settled then return false end
    local h=hazards[p]
    if not h or h.session~=s then h={session=s,state=H.new()};hazards[p]=h end
    local east,north
    local x,y=getElementPosition(p)
    if type(x)=='number' and type(y)=='number' and eligible(p,s) then east,north=x-s.anchor[1],y-s.anchor[2] end
    local now=getTickCount()
    local event=H.step(h.state,contract.hazard,career(p).calm==true,acquiring,east,north,now)
    if event=='interrupt' then
        if scans[p] then stopScan(p) end
        auto[p]=nil
        tell(p,string.format('%s Acquisition stopped for %d s; observations kept.',contract.hazard.text,H.remaining_s(h.state,now)))
    elseif event=='recover' then
        tell(p,'Hazard cleared: resume acquisition.')
    end
    return H.holding(h.state),event
end
local function holdMessage(p,s)
    if not hazardCheck(p,s,false) then return false end
    tell(p,string.format('Hazard hold: %d s left.',H.remaining_s(hazards[p].state,getTickCount())))
    return true
end
local function discard(p)
    local s=sessions[p]
    if not s or not pointcloud(contractOf(s)) then tell(p,'Only a raw LiDAR record can be discarded.');return end
    if s.data.settled then tell(p,'Already delivered.');return end
    local now=getTickCount()
    if not discards[p] or now<discards[p] or now-discards[p]>5000 then
        discards[p]=now
        tell(p,string.format('Discard %d raw returns? Repeat /gsadiscard within 5 s to confirm.',s.data.returns));return
    end
    discards[p]=nil;scans[p]=nil
    local previous=s.data
    s.data=L.new(previous.contract_id)
    -- The base keeps logging on its mark.
    s.data.base=previous.base
    if accountKey(p) and not persist(p,s) then s.data=previous;tell(p,'Save failed; record kept.');return end
    tell(p,'Raw LiDAR record discarded. Start the profiler for a new acquisition.')
end
local function lidarStep(p,scan,now)
    local s=valid(p) and sessions[p]
    if not s or s.data.settled then scans[p]=nil;return end
    if not eligible(p,s) or isPedDead(p) then
        stopScan(p,'Profiler stopped: acquisition interrupted. Returns kept.');snapshot(p);return
    end
    local contract=contractOf(s)
    local frame=platformFrame(p)
    if not frame or frame.profile~=contract.platform or not frame.rotation then
        stopScan(p,'Profiler stopped: it needs the car roof mount.');snapshot(p);return
    end
    -- Lines are stamped in the sensor clock, which lags the server by the
    -- physical offset; acquisition uses the physical mount.
    local physical=physicalMount(p)
    local due=L.due(scan.schedule,now-physical.lag_ms)
    local pos=S.to_engine(frame.position)
    if math.abs(pos[1]-s.anchor[1])>40 or math.abs(pos[2]-s.anchor[2])>40 then
        -- Outside the survey area the profiler records nothing.
        scan.last=nil
    else
        local r=frame.rotation
        local q=L.body_to_map(P.body_rotation(r[1],r[2],r[3]))
        local cur={t=now,position=frame.position,body_to_map_xyzw=q}
        local estimate,sigma,source=frame.position,0,'ideal'
        local raw
        if integrated(s) then
            local nav=navs[p]
            estimate=nil
            if nav and nav.key==frame.key and nav.filter then
                local e=N.at(nav.filter,now/1000)
                estimate,sigma,source=N.position(e),N.sigma_3d(e),'integrated'
                -- PPK contracts log this tick's raw measurements with the sample.
                if ppk(contract) then
                    raw=nav.measured
                    if not raw or raw.t~=now/1000 then estimate=nil end
                end
            end
        end
        -- Without an estimated pose the lines stay raw but unreferenced.
        if estimate and not L.record_pose(s.data,now,estimate,q,sigma,source,raw) then
            stopScan(p,'Profiler stopped: trajectory storage full or clock reset.');snapshot(p);return
        end
        scan.targets=scan.targets or L.targets(contract,S.from_engine(s.anchor))
        for _,t in ipairs(due) do
            local pose=L.pose_at(scan.last,cur,t+physical.lag_ms)
            if pose then
                if not L.record(s.data,t,L.scan(pose,scan.targets,scan.rng,physical.mount)) then
                    stopScan(p,'Profiler storage full: deliver, or /gsadiscard twice to start over.');snapshot(p);return
                end
            else L.drop(s.data,1) end
        end
        scan.last=cur
    end
    if now-scan.saved>=2000 then scan.saved=now;persist(p,s) end
    if now-scan.shown>=1000 then scan.shown=now;snapshot(p) end
end
toggleScan=function(p)
    local s=sessions[p]
    if scans[p] then
        stopScan(p,string.format('Profiler stopped: %d returns in %d lines saved.',s.data.returns,#s.data.lines));return
    end
    if not s or not eligible(p,s) then tell(p,'Start the contract in the same interior/dimension.');return end
    local contract=contractOf(s)
    if s.data.settled then tell(p,'Already delivered.');return end
    if isPedDead(p) then tell(p,'Respawn to continue.');return end
    local profile=career(p)
    if not C.may_use(profile,contract,'profiler') then
        tell(p,'No '..K.item.profiler.name..' owned. Buy it on the contract board.');return
    end
    local frame,err=platformFrame(p)
    if not frame then tell(p,err);return end
    if frame.profile~=contract.platform then tell(p,'The profiler is roof-mounted: drive a car.');return end
    if not C.may_use(profile,contract,frame.profile) then
        tell(p,'No '..K.item[frame.profile].name..' owned. Buy it on the contract board.');return
    end
    if integrated(s) and not C.may_use(profile,contract,'nav-unit') then
        tell(p,'No '..K.item['nav-unit'].name..' owned. Buy it on the contract board.');return
    end
    if full(s.data) then tell(p,'Profiler storage full. Deliver, or /gsadiscard twice to start over.');return end
    if holdMessage(p,s) then return end
    local now=getTickCount()
    L.begin_pass(s.data)
    -- The first line's truth time (sensor time plus the clock lag) must not
    -- precede the first pose sample, or it would be dropped for a negative lag.
    local lead=math.max(0,-physicalMount(p).lag_ms)
    scans[p]={schedule=L.schedule(now+lead),rng=N.rng(now+104729),saved=now,shown=now}
    -- With no lead, the first line is due now, at the current pose.
    lidarStep(p,scans[p],now)
    if not scans[p] then return end
    tell(p,string.format('Profiler scanning %d lines/s. Drive past the panels below %d km/h for density.',
        math.floor(1000/L.profiler.line_period_ms),math.floor(contract.max_speed_hint_mps*3.6)))
end
local function toggleAuto(p)
    local session=sessions[p]
    if session and pointcloud(contractOf(session)) then toggleScan(p);return end
    if auto[p] then auto[p]=nil;tell(p,'Automatic acquisition stopped.');return end
    if not session or session.data.settled then tell(p,'Start an unsettled contract first.');return end
    if isPedDead(p) then tell(p,'Respawn before enabling automatic capture.');return end
    local frame,err=platformFrame(p)
    if not frame then tell(p,err);return end
    if holdMessage(p,session) then return end
    auto[p]={};tell(p,'Automatic distance-triggered acquisition enabled.')
end
local function switchLens(p)
    local session=sessions[p]
    if session and pointcloud(contractOf(session)) then tell(p,'This contract uses the LiDAR profiler, not a camera lens.');return end
    if not session or session.data.settled then tell(p,'Start an unsettled contract first.');return end
    local previous=session.data.lens
    local nextLens=previous==F.standard and F.wide or F.standard
    if not C.may_use(career(p),contractOf(session),nextLens) then
        tell(p,F.lenses[nextLens].name..' lens not owned. Buy it on the contract board.');return
    end
    session.data.lens=nextLens
    if accountKey(p) and not persist(p,session) then
        session.data.lens=previous
        tell(p,'Could not save lens selection.')
        return
    end
    tell(p,F.lenses[nextLens].name..' lens equipped for subsequent exposures.')
end
local function contracts(p)
    local profile=career(p)
    tell(p,string.format('Balance %d Coords. Contracts (use /gsaaccept <id>):',C.balance(profile)))
    for _,c in ipairs(K.catalog) do
        outputChatBox(string.format('  %s [%s] %s, %d Coords, %s',c.id,C.status(profile,c),c.title,c.payment,c.site and c.site.name or 'anywhere'),p,180,230,255)
    end
    for _,e in ipairs(K.equipment) do
        outputChatBox(string.format('  %s: %s, %d Coords%s (/gsabuy %s)',e.id,e.name,e.price,C.owns(profile,e.id) and ' [owned]' or '',e.id),p,180,230,255)
    end
end
-- Writes the processed point cloud as ASCII PLY inside this resource's
-- folder on the server (exports/<contract>-<account>.ply), overwriting the
-- previous export. Presentation and analysis only: QC never reads it.
local function export(p)
    local s=sessions[p]
    if not s or not pointcloud(contractOf(s)) then tell(p,'Start a LiDAR contract to export its point cloud.');return end
    if scans[p] then tell(p,'Stop the profiler before exporting.');return end
    local contract=contractOf(s)
    local product=lidarQC(p,s)
    if #product.points==0 then tell(p,'No georeferenced points to export yet.');return end
    local a=accountKey(p)
    local owner=a and string.gsub(getAccountName(a),'[^%w_%-]','_'):sub(1,32) or 'guest'
    local path='exports/'..contract.id..'-'..owner..'.ply'
    local text=L.ply(product,contract.max_pose_sigma_m)
    local ok,written=pcall(function()
        local f=fileCreate(path)
        if not f then return false end
        local n=fileWrite(f,text)
        fileClose(f)
        return n==#text
    end)
    if not ok or not written then tell(p,'Could not write '..path..' on the server.');return end
    tell(p,string.format('Exported %d points (%s calibration) to resources/gsa/%s on the server.',
        #product.points,product.calibration_id,path))
end
-- Portable GNSS base: set up on foot on the contract's survey mark. From
-- then on it logs (until the session ends) and its epochs can correct the
-- rover fixes recorded while it was logging.
local function setupBase(p)
    local s=sessions[p]
    if not s or not ppk(contractOf(s)) then tell(p,'No base needed: this site has a correction network.');return end
    local contract=contractOf(s)
    if s.data.settled then tell(p,'Already delivered.');return end
    if s.data.base then tell(p,'The base is already logging on the survey mark.');return end
    if not C.may_use(career(p),contract,'gnss-base') then
        tell(p,'No '..K.item['gnss-base'].name..' owned. Buy it on the contract board.');return
    end
    if not eligible(p,s) or getPedOccupiedVehicle(p) or isPedDead(p) then tell(p,'Set the base up on foot, on the survey mark.');return end
    local x,y=getElementPosition(p)
    local m=markPosition(s)
    local d=math.sqrt((x-m[1])^2+(y-m[2])^2)
    if d>G.max_setup_m then tell(p,string.format('The survey mark is %.0f m away: stand on it (cyan cross).',d));return end
    local previous=s.data.base
    s.data.base=G.base(getTickCount())
    if accountKey(p) and not persist(p,s) then s.data.base=previous;tell(p,'Save failed; base not set up.');return end
    tell(p,'GNSS base logging on the survey mark. Drive your passes now: processing pairs each fix with the base epochs around it.')
end
-- PLAY-04: the calm variant has the same objectives, QC, payments and unlocks.
local function toggleCalm(p)
    local profile=career(p)
    profile.calm=not profile.calm
    if accountKey(p) and not saveCareer(p,profile) then
        profile.calm=not profile.calm
        tell(p,'Could not save the variant.');return
    end
    tell(p,(profile.calm and 'Calm variant: no hazard interruptions.' or 'Hazardous variant: hazards can interrupt acquisition.')
        ..' Objectives, QC and payments are unchanged.')
end
local actions={lens=switchLens,start=start,capture=capture,status=status,deliver=deliver,auto=toggleAuto,
    contracts=contracts,discard=discard,calm=toggleCalm,export=export,base=setupBase}
local argumentActions={accept=accept,buy=buy}
local function dispatch(p,action,argument)
    if not valid(p) or type(action)~='string' then return end
    if action~='sync' and not actions[action] and not argumentActions[action] then return end
    if argumentActions[action] and (type(argument)~='string' or #argument>64) then return end
    -- Shared throttle for command and remote actions; handle tick rollover.
    local now=getTickCount()
    local previous=actionTimes[p]
    if previous and now>=previous and now-previous<400 then return end
    actionTimes[p]=now
    feedback[p]=nil
    if actions[action] then actions[action](p)
    elseif argumentActions[action] then argumentActions[action](p,argument) end
    snapshot(p)
end
for _,action in ipairs({'start','capture','status','deliver','auto','lens','contracts','discard','calm','export','base'}) do
    local name=action
    addCommandHandler('gsa'..name,function(p) dispatch(p,name) end)
end
addCommandHandler('gsaaccept',function(p,_,id) dispatch(p,'accept',id) end)
addCommandHandler('gsabuy',function(p,_,item) dispatch(p,'buy',item) end)
addEvent('gsa:surveyAction',true)
addEventHandler('gsa:surveyAction',resourceRoot,function(action,argument)
    -- MTA's client is the authenticated sender, not an argument or source.
    if source~=resourceRoot or not client then return end
    dispatch(client,action,argument)
end,false)
local function reset(p,notify)
    sessions[p]=nil;careers[p]=nil;actionTimes[p]=nil;feedback[p]=nil;auto[p]=nil;navs[p]=nil
    scans[p]=nil;qcCache[p]=nil;discards[p]=nil;mounts[p]=nil;calibrations[p]=nil;hazards[p]=nil;saveWarned[p]=nil
    if notify and valid(p) then snapshot(p) end
end
addEventHandler('onPlayerQuit',root,function()
    -- Lines since the last periodic save belong to this account: keep them.
    if scans[source] and sessions[source] then persist(source,sessions[source]) end
    reset(source,false)
end)
addEventHandler('onPlayerLogout',root,function() reset(source,true) end)
addEventHandler('onPlayerLogin',root,function() reset(source,true) end)
-- Death stops automatic acquisition; the contract and its observations survive.
addEventHandler('onPlayerWasted',root,function()
    local p=source
    if not sessions[p] then return end
    navs[p]=nil
    if scans[p] then stopScan(p,'Profiler stopped: acquisition interrupted. Returns kept.') end
    if auto[p] then auto[p]=nil;tell(p,'Acquisition interrupted: automatic capture stopped. Observations kept.') end
    snapshot(p)
end)
addEventHandler('onPlayerSpawn',root,function() if sessions[source] then snapshot(source) end end)

-- Sample current platform at 5 Hz; never recreate a missed image at an old pose.
setTimer(function()
    local now=getTickCount()
    -- Navigation runs at the same 5 Hz sampling, before any automatic exposure.
    for p,s in pairs(sessions) do
        local frame=valid(p) and integrated(s) and not s.data.settled and eligible(p,s) and not isPedDead(p)
            and C.may_use(career(p),contractOf(s),'nav-unit') and platformFrame(p)
        if frame then navStep(p,s,frame,now) else navs[p]=nil end
    end
    -- Bases log for as long as their session lasts (a clock reset stops them).
    for _,s in pairs(sessions) do
        local b=s.data.base
        if b and not s.data.settled and now>=b.last_ms then b.last_ms=now end
    end
    -- Hazards first: an interruption stops this tick's acquisition.
    for p,s in pairs(sessions) do
        if valid(p) then
            local _,event=hazardCheck(p,s,auto[p]~=nil or scans[p]~=nil)
            if event then snapshot(p) end
        end
    end
    for p,scan in pairs(scans) do lidarStep(p,scan,now) end
    for p,track in pairs(auto) do
        local session=sessions[p]
        if not valid(p) or not session or session.data.settled or #session.data.observations>=120 then
            auto[p]=nil
            if valid(p) then snapshot(p) end
        else
            local frame=eligible(p,session) and platformFrame(p) or nil
            local pos=frame and S.to_engine(frame.position)
            if not frame or math.abs(pos[1]-session.anchor[1])>30 or math.abs(pos[2]-session.anchor[2])>30 then
                track.previous=nil;track.distance=0
            else
                local trigger=P.step(track,{position=frame.position,time_ms=getTickCount(),key=frame.key},P.profiles[frame.profile].spacing)
                if trigger then capture(p,true,frame);snapshot(p) end
            end
        end
    end
end,200,0)
