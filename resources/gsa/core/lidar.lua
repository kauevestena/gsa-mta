-- Transversal LiDAR profiler (MMS-05 first slice). Pure: a physical-time line
-- schedule, raw returns, georeferencing on the recorded estimated trajectory,
-- and point-cloud QC against separate evaluation geometry. No engine API.
-- Body and sensor axes are forward, left, up (science.md). The scan plane is
-- the sensor's left/up plane, so each line sweeps across the direction of travel.
GSA=GSA or {}
local L={}
GSA.lidar=L
local S,Q,K,J=GSA.science,GSA.quality,GSA.contracts,GSA.codec
local add,sub,scale=S.add,S.sub,S.scale
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
local function norm(a) return math.sqrt(dot(a,a)) end
local function int(x) return type(x)=='number' and x%1==0 and math.abs(x)<2^53 end

L.profiler={id='profiler-v1',line_period_ms=50,beams=360,step_deg=1,
    min_range_m=0.5,max_range_m=40,range_sigma_m=0.01,min_incidence_cos=0.1,
    -- Roof rack above the vehicle origin, sensor axes aligned with the body.
    lever_body_m={0,0,1.6},sensor_to_body_xyzw={0,0,0,1}}
L.max_gap_ms=500
-- Storage per contract. Account data has no documented size limit, so the
-- raw record stays bounded (about 70 KB encoded at the return limit).
L.limits={lines=800,returns=4000,trajectory=1500}
L.plane_tolerance_m=0.25
-- Plane RMSE counted excellent: 1.5x the range noise.
L.excellent_plane_rmse_m=0.015
-- A pass contributes to strip agreement on a panel with this many returns.
L.min_strip_returns=30
L.excellent_strip_spread_m=0.02
L.reflectivity={panel=0.6,box=0.3,ground=0.25}
-- Facade materials (diffuse reflectivity at the profiler wavelength).
L.materials={concrete=0.6,dark=0.025}
-- Received signal: reflectivity x incidence cosine x range falloff (beyond
-- 10 m) x two-way atmospheric transmission exp(-2 sigma r). Below this
-- threshold there is no return. Intensity is 255 x signal, so dry-weather
-- intensities are unchanged by the model.
L.detection_min=0.004
-- Fog backscatter: per beam, chance of a weak false return from droplets
-- 0.5 to 2 m away, proportional to the extinction coefficient.
L.clutter_per_extinction=0.05

local cosTable,sinTable={},{}
for b=0,L.profiler.beams-1 do
    local a=math.rad(-180+b*L.profiler.step_deg)
    cosTable[b],sinTable[b]=math.cos(a),math.sin(a)
end
-- Beam b direction in sensor axes: 0 points right, 90 down, 180 left, 270 up.
function L.direction(b)
    assert(int(b) and b>=0 and b<L.profiler.beams,'invalid beam')
    return {0,cosTable[b],sinTable[b]}
end
-- The engine's vehicle quaternion maps (right, forward, up) to ENU; the body
-- frame is (forward, left, up), a +90 degree turn about up away from it.
local half=math.sqrt(0.5)
function L.body_to_map(right_forward_up_xyzw)
    return S.compose_rotation(right_forward_up_xyzw,{0,0,half,half})
end

-- Virtual geometry in ENU: facade panels (front faces only) and obstruction boxes.
function L.targets(contract,anchor)
    local out={}
    for _,p in ipairs(contract.panels) do
        local n,h=Q.axes(Q.normals[p.facing])
        out[#out+1]={kind='panel',center=add(anchor,p.offset),normal=n,h=h,
            reflectivity=L.materials[p.material or 'concrete']}
    end
    for _,b in ipairs(contract.obstructions) do
        local lo,hi=add(anchor,b.min),add(anchor,b.max)
        out[#out+1]={kind='box',min=lo,max=hi,center=scale(add(lo,hi),0.5)}
    end
    -- Pavement inspection squares: horizontal asphalt at the anchor height,
    -- with an optional rectangular pit (offsets relative to the square).
    for _,q in ipairs(contract.squares or {}) do
        local c=add(anchor,q.offset)
        local t={kind='ground',center=c,half=q.size/2}
        if q.defect then
            local d=q.defect
            t.pit={c[1]+d.offset[1]-d.size[1]/2,c[2]+d.offset[2]-d.size[2]/2,
                c[1]+d.offset[1]+d.size[1]/2,c[2]+d.offset[2]+d.size[2]/2,d.depth}
        end
        out[#out+1]=t
    end
    -- Atmosphere along every beam (per metre); zero in clear weather.
    out.extinction_per_m=contract.fog and contract.fog.extinction_per_m or 0
    return out
end
local function hitPanel(o,d,t)
    local den=dot(d,t.normal)
    if den>=0 then return nil end
    local dist=dot(sub(t.center,o),t.normal)/den
    if dist<=0 then return nil end
    local r=sub(add(o,scale(d,dist)),t.center)
    if math.abs(dot(r,t.h))>1 or math.abs(r[3])>1 then return nil end
    return dist,-den
end
local function hitBox(o,d,b)
    local lo,hi,axis=-math.huge,math.huge,nil
    for i=1,3 do
        if math.abs(d[i])<1e-12 then
            if o[i]<b.min[i] or o[i]>b.max[i] then return nil end
        else
            local t1,t2=(b.min[i]-o[i])/d[i],(b.max[i]-o[i])/d[i]
            if math.min(t1,t2)>lo then lo=math.min(t1,t2);axis=i end
            hi=math.min(hi,math.max(t1,t2))
            if lo>hi then return nil end
        end
    end
    if not axis or lo<=0 then return nil end -- sensor inside the box, or behind
    return lo,math.abs(d[axis])
end
-- Ground square from above. A ray entering a pit's opening hits its floor
-- if the floor point is still inside the opening; otherwise it meets a pit
-- wall, which is not modelled and gives no return.
local function hitGround(o,d,t)
    if d[3]>=0 then return nil end
    local z=t.center[3]
    local dist=(z-o[3])/d[3]
    if dist<=0 then return nil end
    local x,y=o[1]+d[1]*dist,o[2]+d[2]*dist
    if math.abs(x-t.center[1])>t.half or math.abs(y-t.center[2])>t.half then return nil end
    local pit=t.pit
    if pit and x>=pit[1] and x<=pit[3] and y>=pit[2] and y<=pit[4] then
        dist=(z-pit[5]-o[3])/d[3]
        x,y=o[1]+d[1]*dist,o[2]+d[2]*dist
        if x<pit[1] or x>pit[3] or y<pit[2] or y>pit[4] then return nil end
    end
    return dist,-d[3]
end
-- One scan line at a pose {position, body_to_map_xyzw}. First return only;
-- no return beyond range, at grazing incidence or where nothing is hit.
-- rng (optional) adds range noise; nil gives exact ranges for analysis.
-- mount (optional) is the physical mounting; nominal when omitted.
function L.scan(pose,targets,rng,mount)
    local profile=L.profiler
    mount=mount or profile
    local q=pose.body_to_map_xyzw
    local origin=add(pose.position,S.rotate(q,mount.lever_body_m))
    local sensor=S.compose_rotation(q,mount.sensor_to_body_xyzw)
    local forward,left,up=S.rotate(sensor,{1,0,0}),S.rotate(sensor,{0,1,0}),S.rotate(sensor,{0,0,1})
    -- Only targets within range that straddle the scan plane can return.
    local near={}
    for _,t in ipairs(targets) do
        if norm(sub(t.center,origin))<=profile.max_range_m+3 then
            local corners={}
            if t.kind=='panel' then
                for _,u in ipairs({-1,1}) do for _,v in ipairs({-1,1}) do
                    corners[#corners+1]=add(t.center,{t.h[1]*u,t.h[2]*u,v})
                end end
            elseif t.kind=='ground' then
                for _,u in ipairs({-1,1}) do for _,v in ipairs({-1,1}) do
                    corners[#corners+1]=add(t.center,{t.half*u,t.half*v,0})
                end end
            else
                for i=0,7 do
                    corners[#corners+1]={i%2==0 and t.min[1] or t.max[1],math.floor(i/2)%2==0 and t.min[2] or t.max[2],
                        i<4 and t.min[3] or t.max[3]}
                end
            end
            local below,above=false,false
            for _,k in ipairs(corners) do
                local side=dot(sub(k,origin),forward)
                if side<=1e-6 then below=true end
                if side>=-1e-6 then above=true end
            end
            if below and above then near[#near+1]=t end
        end
    end
    local returns={}
    if #near==0 then return returns end
    local sigma=targets.extinction_per_m or 0
    local clutter=rng and math.min(1,sigma*L.clutter_per_extinction) or 0
    for b=0,profile.beams-1 do
        local c,s=cosTable[b],sinTable[b]
        local d={left[1]*c+up[1]*s,left[2]*c+up[2]*s,left[3]*c+up[3]*s}
        local best,incidence,hit
        for _,t in ipairs(near) do
            local dist,cos
            if t.kind=='panel' then dist,cos=hitPanel(origin,d,t)
            elseif t.kind=='ground' then dist,cos=hitGround(origin,d,t)
            else dist,cos=hitBox(origin,d,t) end
            if dist and (not best or dist<best) then best,incidence,hit=dist,cos,t end
        end
        local echo
        if best and best>=profile.min_range_m and best<=profile.max_range_m and incidence>=profile.min_incidence_cos then
            local rho=hit.reflectivity or L.reflectivity[hit.kind]
            local signal=rho*incidence*math.min(1,(10/best)^2)*math.exp(-2*sigma*best)
            if signal>=L.detection_min then
                local measured=best+(rng and rng.normal()*profile.range_sigma_m or 0)
                echo={b,math.floor(measured*1000+0.5),math.max(1,math.min(255,math.floor(255*signal+0.5))),1}
            end
        end
        -- A droplet echo before the target is return 1 and the target, still
        -- reached by the rest of the pulse, return 2. Beyond the target the
        -- beam is blocked, so there is no droplet echo.
        if clutter>0 and rng.uniform()<clutter then
            local r=math.floor((0.5+1.5*rng.uniform())*1000+0.5)
            local intensity=1+math.floor(4*rng.uniform())
            if not echo or r<echo[2] then
                returns[#returns+1]={b,r,intensity,1}
                if echo then echo[4]=2 end
            end
        end
        if echo then returns[#returns+1]=echo end
    end
    return returns
end

-- Line k is due at t0 + k*period in physical time, however often it is polled.
function L.schedule(t0_ms)
    assert(int(t0_ms),'invalid schedule start')
    return {t0=t0_ms,k=0}
end
function L.due(schedule,now_ms)
    local out,period={},L.profiler.line_period_ms
    while schedule.t0+schedule.k*period<=now_ms do
        out[#out+1]=schedule.t0+schedule.k*period
        schedule.k=schedule.k+1
    end
    return out
end
-- Pose between two samples {t, position, body_to_map_xyzw}; nil if the line
-- falls outside them or the sampling gap is too long to interpolate.
function L.pose_at(a,b,t)
    if not b or t>b.t then return nil,'pose_unavailable' end
    if t==b.t then return {position=b.position,body_to_map_xyzw=b.body_to_map_xyzw} end
    if not a or t<a.t or b.t-a.t>L.max_gap_ms then return nil,'pose_unavailable' end
    local f=(t-a.t)/(b.t-a.t)
    return {position=add(a.position,scale(sub(b.position,a.position),f)),
        body_to_map_xyzw=S.slerp(a.body_to_map_xyzw,b.body_to_map_xyzw,f)}
end

-- Raw record: scheduled/dropped line counts, lines with returns
-- {t=ms, p=pass, r={{beam, range_mm, intensity, return_number}}}, and the estimated
-- trajectory [t_ms, e_mm, n_mm, u_mm, qx, qy, qz, qw (x1e6), sigma_mm].
local function contract(id)
    local c=K.get(id)
    assert(c and (c.product=='pointcloud' or c.product=='calibration' or c.product=='pavement'),'not a LiDAR contract')
    return c
end
function L.new(contract_id)
    contract(contract_id)
    return {schema_version=1,contract_id=contract_id,profile=L.profiler.id,pose_source=nil,
        lines={},trajectory={},scheduled=0,dropped=0,returns=0,passes=0,settled=false,payment=0}
end
-- Each time the profiler is switched on a new pass begins; lines carry it.
function L.begin_pass(s)
    s.passes=s.passes+1
    return s.passes
end
function L.drop(s,count)
    s.scheduled=s.scheduled+count;s.dropped=s.dropped+count
end
function L.record(s,t_ms,returns)
    assert(int(t_ms),'invalid line time')
    local last=s.lines[#s.lines]
    if last and t_ms<=last.t then return false,'nonmonotone' end
    if #returns>0 and (#s.lines>=L.limits.lines or s.returns+#returns>L.limits.returns) then
        return false,'storage_full'
    end
    s.scheduled=s.scheduled+1
    if #returns>0 then
        s.lines[#s.lines+1]={t=t_ms,p=math.max(1,s.passes),r=returns}
        s.returns=s.returns+#returns
    end
    return true
end
local function mm(x) return math.floor(x*1000+0.5) end
-- Raw navigation measurements at a trajectory sample, kept for PPK reruns:
-- {t, accel e/n/u (mm/s2), wheel speed (mm/s), slip (per mille, -1 for no
-- wheel reading)} plus the GNSS fix e/n/u (mm) when one was taken.
function L.raw_row(t_ms,m)
    local row={t_ms,mm(m.accel[1]),mm(m.accel[2]),mm(m.accel[3]),m.speed and mm(m.speed) or 0,
        m.speed and math.floor((m.slip or 0)*1000+0.5) or -1}
    if m.fix then row[7],row[8],row[9]=mm(m.fix[1]),mm(m.fix[2]),mm(m.fix[3]) end
    return row
end
function L.valid_raw_row(row,t_ms)
    if type(row)~='table' or (#row~=6 and #row~=9) or row[1]~=t_ms then return false end
    for i=1,#row do if not int(row[i]) then return false end end
    return row[6]>=-1 and row[6]<=1000 and (row[6]>=0 or row[5]==0)
end
-- raw: optional measurement table (N.sense's nav.measured) logged with the
-- sample. Once a session logs raw measurements, every sample must.
function L.record_pose(s,t_ms,position,body_to_map,sigma_m,source,raw)
    assert(int(t_ms) and (source=='ideal' or source=='integrated'),'invalid trajectory sample')
    assert(s.pose_source==nil or s.pose_source==source,'mixed pose sources')
    local last=s.trajectory[#s.trajectory]
    if last and t_ms<=last[1] then return false,'nonmonotone' end
    if #s.trajectory>=L.limits.trajectory then return false,'storage_full' end
    if #s.trajectory>0 and (s.raw~=nil)~=(raw~=nil) then return false,'raw_log_mismatch' end
    if raw then s.raw=s.raw or {};s.raw[#s.raw+1]=L.raw_row(t_ms,raw) end
    local q=body_to_map
    local n=math.sqrt(q[1]^2+q[2]^2+q[3]^2+q[4]^2)
    s.pose_source=source
    s.trajectory[#s.trajectory+1]={t_ms,mm(position[1]),mm(position[2]),mm(position[3]),
        math.floor(q[1]/n*1e6+0.5),math.floor(q[2]/n*1e6+0.5),math.floor(q[3]/n*1e6+0.5),
        math.floor(q[4]/n*1e6+0.5),mm(sigma_m or 0)}
    return true
end
local function sample(row)
    return {t=row[1],position={row[2]/1000,row[3]/1000,row[4]/1000},
        body_to_map_xyzw={row[5]/1e6,row[6]/1e6,row[7]/1e6,row[8]/1e6},sigma_m=row[9]/1000}
end

L.sample=sample
-- Points are always regenerated from the raw returns and the trajectory, with
-- an estimated calibration {id, lever_body_m, sensor_to_body_xyzw,
-- time_offset_s} (nominal when omitted). Line times are in the sensor clock.
function L.process(s,calibration)
    local cal=calibration or {id='nominal',lever_body_m=L.profiler.lever_body_m,
        sensor_to_body_xyzw=L.profiler.sensor_to_body_xyzw,time_offset_s=0}
    local offset=cal.time_offset_s*1000
    local points,unreferenced,j={},0,1
    local tr=s.trajectory
    for _,line in ipairs(s.lines) do
        local t=line.t+offset
        while j<#tr and tr[j+1][1]<t do j=j+1 end
        local a,b=tr[j],tr[j+1]
        if a and a[1]==t then b=a end
        local ok=a and b and a[1]<=t and b[1]>=t and b[1]-a[1]<=L.max_gap_ms
        if not ok then unreferenced=unreferenced+#line.r
        else
            local A,B=sample(a),sample(b)
            local input={estimated_time_offset_s=cal.time_offset_s,lever_arm_body_m=cal.lever_body_m,
                sensor_to_body_xyzw=cal.sensor_to_body_xyzw,
                trajectory={{time_s=A.t/1000,position_enu_m=A.position,body_to_map_xyzw=A.body_to_map_xyzw},
                    {time_s=B.t/1000,position_enu_m=B.position,body_to_map_xyzw=B.body_to_map_xyzw}}}
            local f=a==b and 0 or (t-a[1])/(b[1]-a[1])
            local sigma=A.sigma_m+(B.sigma_m-A.sigma_m)*f
            for _,r in ipairs(line.r) do
                input.sensor_point_m=scale(L.direction(r[1]),r[2]/1000)
                points[#points+1]={enu_m=S.transform(input,line.t/1000),intensity=r[3],t=line.t,
                    beam=r[1],sigma_m=sigma,pass=line.p,return_number=r[4]}
            end
        end
    end
    return {contract_id=s.contract_id,points=points,unreferenced=unreferenced,lines=#s.lines,
        scheduled=s.scheduled,dropped=s.dropped,returns=s.returns,pose_source=s.pose_source,calibration_id=cal.id}
end
-- Evaluation geometry (panel centres) is passed separately, as for facades.
-- Density is distinct returns per m2 of each 1 m2 panel cell within the
-- plane tolerance; a cell is covered at the contract's minimum density.
function L.evaluate(product,refs)
    local c=contract(product.contract_id)
    local panels={}
    for _,p in ipairs(c.panels) do
        local center=refs[p.id]
        if type(center)~='table' then return {status='invalid',reason='missing_reference'} end
        local n,h=Q.axes(Q.normals[p.facing])
        panels[#panels+1]={id=p.id,center=center,normal=n,h=h,counts={0,0,0,0},strips={}}
    end
    local sum,assigned,uncertain=0,0,0
    local function assign(point)
        for _,p in ipairs(panels) do
            local r=sub(point.enu_m,p.center)
            local d=dot(r,p.normal)
            local u,v=dot(r,p.h),r[3]
            if math.abs(d)<=L.plane_tolerance_m and math.abs(u)<=1 and math.abs(v)<=1 then
                local cell=1+(u>=0 and 1 or 0)+(v>=0 and 2 or 0)
                p.counts[cell]=p.counts[cell]+1
                sum=sum+d*d;assigned=assigned+1
                local strip=p.strips[point.pass] or {n=0,d=0}
                strip.n=strip.n+1;strip.d=strip.d+d
                p.strips[point.pass]=strip
                return
            end
        end
    end
    -- Returns georeferenced from a pose less certain than the contract allows
    -- are excluded and counted.
    local limit=c.max_pose_sigma_m or math.huge
    for _,point in ipairs(product.points) do
        if point.sigma_m>limit then uncertain=uncertain+1 else assign(point) end
    end
    local covered,cells,density={},0,{}
    for _,p in ipairs(panels) do
        covered[p.id]={};density[p.id]=p.counts
        for cell=1,4 do
            if p.counts[cell]>=c.min_density_per_m2 then covered[p.id][#covered[p.id]+1]=cell;cells=cells+1 end
        end
    end
    local required=4*#panels
    local q={covered_cells=covered,cell_density=density,covered_area_m2=cells,required_area_m2=required,
        area_coverage=cells/required,mean_density=assigned/required,assigned=assigned,uncertain=uncertain}
    if assigned==0 then q.status,q.reason='insufficient','no_returns';return q end
    q.plane_rmse_m=math.sqrt(sum/assigned)
    -- Strip agreement: where two or more passes saw a panel, the spread of
    -- their mean offsets along its normal. It needs no reference geometry,
    -- so it exposes relative trajectory error between passes.
    -- Reported as the RMS over overlapping panels of the max-min spread.
    local overlap,strips,ss={},0,0
    for _,p in ipairs(panels) do
        local lo,hi,k=math.huge,-math.huge,0
        for _,strip in pairs(p.strips) do
            if strip.n>=L.min_strip_returns then
                local m=strip.d/strip.n
                lo,hi,k=math.min(lo,m),math.max(hi,m),k+1
            end
        end
        if k>=2 then overlap[p.id]=hi-lo;strips=strips+1;ss=ss+(hi-lo)^2 end
    end
    q.strip_spread_by_panel=overlap
    q.overlap_panels=strips
    local spread=strips>0 and math.sqrt(ss/strips) or 0
    if strips>0 then q.strip_spread_m=spread end
    local metrics={{value=q.area_coverage,limit=c.min_coverage,excellent=1},
        {value=q.mean_density,limit=c.min_density_per_m2,excellent=2*c.min_density_per_m2},
        {value=q.plane_rmse_m,limit=c.max_plane_rmse_m,excellent=L.excellent_plane_rmse_m}}
    if q.area_coverage<c.min_coverage then q.status,q.reason='rejected','coverage_limit'
    elseif c.max_strip_spread_m and strips<c.min_overlap_panels then q.status,q.reason='rejected','overlap_limit'
    elseif c.max_strip_spread_m and spread>c.max_strip_spread_m then q.status,q.reason='rejected','strip_spread_limit'
    elseif q.plane_rmse_m>c.max_plane_rmse_m then q.status,q.reason='rejected','plane_rmse_limit'
    else
        q.status='approved'
        if c.max_strip_spread_m then
            metrics[#metrics+1]={value=spread,limit=c.max_strip_spread_m,excellent=L.excellent_strip_spread_m}
        end
        q.settlement=K.settlement(c,metrics)
    end
    return q
end
function L.deliver(s,refs,calibration)
    if s.settled then return {status='already_settled',payment=s.payment} end
    local q=L.evaluate(L.process(s,calibration),refs)
    if q.status=='approved' then
        s.settled=true;s.payment=q.settlement.payment;s.stars=q.settlement.stars
        q.payment=s.payment
    end
    return q
end
-- ASCII PLY of a processed product in MTA world coordinates (metres; add
-- the datum origin in the header for the SCI-02 map frame). Every point is
-- written, with its pass, time, intensity, pose sigma and whether QC may use
-- it. The text is built in chunks; callers write it as returned.
function L.ply(product,max_sigma_m)
    local limit=max_sigma_m or math.huge
    local o=S.to_engine({0,0,0})
    local out={'ply','format ascii 1.0',
        'comment GSA LiDAR '..product.contract_id..' profiler '..L.profiler.id..' calibration '..product.calibration_id,
        'comment pose source '..tostring(product.pose_source)..'; frame MTA world XYZ (east, north, up, metres)',
        string.format('comment map frame %s = world + (%.3f, %.3f, %.3f)',S.datum_id,-o[1],-o[2],-o[3]),
        'element vertex '..#product.points,
        'property double x','property double y','property double z',
        'property uchar intensity','property ushort pass','property uint time_ms',
        'property float sigma_m','property uchar usable','property uchar return_number','end_header'}
    for _,p in ipairs(product.points) do
        local e=S.to_engine(p.enu_m)
        out[#out+1]=string.format('%.3f %.3f %.3f %d %d %d %.3f %d %d',e[1],e[2],e[3],p.intensity,p.pass or 1,
            p.t%4294967296,p.sigma_m,p.sigma_m<=limit and 1 or 0,p.return_number or 1)
    end
    return table.concat(out,'\n')..'\n'
end
-- Presentation only: a deterministic stride subset of points. QC never reads it.
function L.lod(points,max)
    local out={}
    if #points==0 or max<1 then return out end
    local stride=math.max(1,math.ceil(#points/max))
    for i=1,#points,stride do out[#out+1]=points[i] end
    return out
end
-- Restores re-validate every raw record; tampered saves are refused.
function L.restore(raw)
    local d=J.decode(raw)
    assert(type(d)=='table' and d.schema_version==1 and type(d.contract_id)=='string','invalid lidar save')
    local c=contract(d.contract_id)
    assert(d.profile==L.profiler.id,'unknown profiler')
    assert(type(d.settled)=='boolean','invalid settlement')
    assert(d.settled and K.valid_payment(c,d.payment,d.stars) or (not d.settled and d.payment==0 and d.stars==nil),'invalid settlement')
    assert(type(d.lines)=='table' and type(d.trajectory)=='table','invalid lidar save')
    assert(int(d.scheduled) and int(d.dropped) and d.dropped>=0 and d.scheduled>=d.dropped+#d.lines,'invalid counts')
    local s=L.new(c.id)
    for _,row in ipairs(d.trajectory) do
        assert(type(row)=='table' and #row==9,'invalid trajectory sample')
        for i=1,9 do assert(int(row[i]),'invalid trajectory sample') end
        assert(row[9]>=0 and math.abs(row[5]^2+row[6]^2+row[7]^2+row[8]^2-1e12)<1e7,'invalid trajectory sample')
        local smp=sample(row)
        assert(L.record_pose(s,row[1],smp.position,smp.body_to_map_xyzw,smp.sigma_m,d.pose_source),'invalid trajectory order')
    end
    if d.raw~=nil then
        assert(type(d.raw)=='table' and #d.raw==#d.trajectory and #d.raw>0,'invalid raw log')
        s.raw={}
        for i,row in ipairs(d.raw) do
            assert(L.valid_raw_row(row,d.trajectory[i][1]),'invalid raw log')
            s.raw[i]=row
        end
    end
    if d.base~=nil then
        assert(GSA.ppk and GSA.ppk.valid_base(d.base) and c.gnss=='autonomous','invalid base record')
        s.base={start_ms=d.base.start_ms,last_ms=d.base.last_ms}
    end
    -- Saves made before passes were recorded hold one pass.
    local passes=d.passes==nil and (#d.lines>0 and 1 or 0) or d.passes
    assert(int(passes) and passes>=0,'invalid pass count')
    s.passes=passes
    local lastPass=1
    for _,line in ipairs(d.lines) do
        assert(type(line)=='table' and type(line.r)=='table' and #line.r>0,'invalid line')
        local p=line.p==nil and 1 or line.p
        assert(int(p) and p>=lastPass and p<=math.max(1,passes),'invalid pass')
        lastPass=p
        for i,r in ipairs(line.r) do
            assert(type(r)=='table' and #r==4 and int(r[1]) and r[1]>=0 and r[1]<L.profiler.beams
                and int(r[2]) and r[2]>0 and r[2]<=L.profiler.max_range_m*1000+100
                and int(r[3]) and r[3]>=1 and r[3]<=255 and (r[4]==1 or r[4]==2),'invalid return')
            -- A second return follows the first return of the same beam, farther out.
            local prev=line.r[i-1]
            assert(r[4]==1 or (prev and prev[1]==r[1] and prev[4]==1 and prev[2]<r[2]),'invalid return number')
        end
        assert(L.record(s,line.t,line.r),'invalid line order or storage')
        s.lines[#s.lines].p=p
    end
    assert(s.returns==d.returns,'invalid return count')
    s.scheduled,s.dropped=d.scheduled,d.dropped
    s.settled,s.payment,s.stars=d.settled,d.payment,d.stars
    return s
end
