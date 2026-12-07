-- First MMS contract: observation custody, two-view reconstruction and settlement.
-- Feature completeness and sampled synthetic support-area coverage are separate.
local S,C,J=GSA.science,GSA.camera,GSA.codec
local F={}
GSA.facades=F
F.id='facade-training-01'
F.ids={'facade-a','facade-b','facade-c'}
F.observation_limit=120
F.pose_sources={ideal=true,gnss_imu=true}
-- These revision IDs are persisted. Assign a new ID when changing intrinsics.
F.standard='standard-v1'
F.wide='wide-v1'
F.lenses={
    [F.standard]={name='Standard',intrinsics={fx=160,fy=160,cx=160,cy=120,width=320,height=240,k1=0,k2=0}},
    [F.wide]={name='Wide',intrinsics={fx=120,fy=120,cx=160,cy=120,width=320,height=240,k1=0,k2=0}}
}
F.intrinsics=F.lenses[F.standard].intrinsics -- original fixed-camera API
local known={}
for _,id in ipairs(F.ids) do known[id]=true end
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function vec(v,n)
    if type(v)~='table' or #v~=n then return false end
    for i=1,n do if not finite(v[i]) then return false end end
    return true
end
local function norm(v) return math.sqrt(v[1]^2+v[2]^2+v[3]^2) end
function F.new(coverage_required)
    return {schema_version=3,lens=F.standard,pose_source='ideal',contract_id=F.id,observations={},settled=false,payment=0,coverage_required=coverage_required==true}
end
-- Records contain measured pixels and estimated pose only, never target coordinates.
-- Legacy observations without heading retain their original north-facing pose.
function F.acquire(s,o)
    if s.settled then return false,'already_settled' end
    if type(o)~='table' or type(o.id)~='string' or #o.id==0 or #o.id>80
        or not known[o.feature_id] or not vec(o.pixel,2) or not vec(o.origin,3)
        or not finite(o.tick) or o.tick<0 or o.tick%1~=0
        or (o.heading~=nil and not finite(o.heading))
        or type(o.qualified)~='boolean' then return false,'invalid_observation' end
    local record={id=o.id,feature_id=o.feature_id,pixel={o.pixel[1],o.pixel[2]},
        origin={o.origin[1],o.origin[2],o.origin[3]},tick=o.tick,qualified=o.qualified}
    local q=o.camera_to_enu_xyzw
    if q~=nil then
        if o.heading~=nil or not vec(q,4) or math.abs(q[1]^2+q[2]^2+q[3]^2+q[4]^2-1)>1e-6 then
            return false,'invalid_camera_attitude'
        end
        record.camera_to_enu_xyzw={q[1],q[2],q[3],q[4]}
    end
    local lens=F.lenses[F.standard]
    if o.camera~=nil then
        local c=o.camera
        if type(c)~='table' or not F.lenses[c.calibration_id]
            or not finite(c.sample_ms) or c.sample_ms<0 or c.sample_ms>=4294967296 or c.sample_ms%1~=0
            or not finite(c.exposure_s) or c.exposure_s<=0 or not F.pose_sources[c.pose_source]
            or not GSA.platform.profiles[c.platform] or (o.heading==nil and q==nil) then
            return false,'invalid_camera_record'
        end
        lens=F.lenses[c.calibration_id]
        record.camera={calibration_id=c.calibration_id,sample_ms=c.sample_ms,exposure_s=c.exposure_s,
            platform=c.platform,pose_source=c.pose_source}
    end
    if not C.ray(lens.intrinsics,o.pixel) then return false,'invalid_pixel' end
    if o.heading~=nil then record.heading=o.heading end
    if o.cells~=nil then
        if type(o.cells)~='table' or #o.cells>4 then return false,'invalid_cells' end
        local seen={}
        for key,id in pairs(o.cells) do
            if type(key)~='number' or key%1~=0 or key<1 or key>#o.cells or type(id)~='number'
                or id%1~=0 or id<1 or id>4 or seen[id] then return false,'invalid_cells' end
            seen[id]=true
        end
        record.cells={}
        for id=1,4 do if seen[id] then record.cells[#record.cells+1]=id end end
    end
    if o.blur_px~=nil then
        if not finite(o.blur_px) or o.blur_px<0 then return false,'invalid_blur' end
        record.blur_px=o.blur_px
    end
    if s.coverage_required and (record.cells==nil or record.blur_px==nil) then return false,'missing_quality' end
    if record.qualified and record.blur_px and record.blur_px>2 then return false,'invalid_quality' end
    for _,old in ipairs(s.observations) do
        if old.id==record.id then
            if J.encode(old)==J.encode(record) then return true,'duplicate' end
            return false,'conflicting_id'
        end
    end
    if #s.observations>=F.observation_limit then return false,'observation_limit' end
    s.observations[#s.observations+1]=record
    return true
end
local function map_ray(o)
    local lens=F.lenses[o.camera and o.camera.calibration_id or F.standard]
    return GSA.platform.ray(lens.intrinsics,o,o.pixel)
end
local diagnosticOrder={'ray_separation','insufficient_parallax','behind_ray','short_baseline','invalid_triangulation'}
local function featureDiagnostic(observations,best)
    if best then return 'reconstructed' end
    if #observations==0 then return 'no_views' end
    if #observations==1 then return 'single_view' end
    local reasons={}
    for i=1,#observations do for j=i+1,#observations do
        local a,b=observations[i],observations[j]
        if norm(S.sub(a.origin,b.origin))<1 then
            reasons.short_baseline=true
        else
            local p,reason=C.triangulate(a,b)
            if p then reasons.ray_separation=true
            else reasons[reason or 'invalid_triangulation']=true end
        end
    end end
    for _,reason in ipairs(diagnosticOrder) do
        if reasons[reason] then return reason end
    end
    return 'invalid_triangulation'
end
function F.process(s)
    local by={}
    local valid=0
    local covered={}
    for _,o in ipairs(s.observations) do
        if o.qualified then
            valid=valid+1
            covered[o.feature_id]=covered[o.feature_id] or {}
            for _,id in ipairs(o.cells or {}) do covered[o.feature_id][id]=true end
            by[o.feature_id]=by[o.feature_id] or {}
            by[o.feature_id][#by[o.feature_id]+1]=map_ray(o)
        end
    end
    local points,missing,diagnostics={}, {}, {}
    for _,id in ipairs(F.ids) do
        local observations=by[id] or {}
        local best
        for i=1,#observations do for j=i+1,#observations do
            local a,b=observations[i],observations[j]
            -- Distinct viewpoints, minimum baseline, and bounded ray misclosure.
            if norm(S.sub(a.origin,b.origin))>=1 then
                local p=C.triangulate(a,b)
                if p and p.ray_separation_m<=0.10 and
                    (not best or p.convergence_rad>best.convergence_rad) then best=p end
            end
        end end
        diagnostics[id]=featureDiagnostic(observations,best)
        if best then points[#points+1]={feature_id=id,enu_m=best.enu_m,
            ray_separation_m=best.ray_separation_m}
        else missing[#missing+1]=id end
    end
    local count,by_panel=0,{}
    for _,id in ipairs(F.ids) do
        local cells={}
        for cell=1,4 do
            if covered[id] and covered[id][cell] then cells[#cells+1]=cell;count=count+1 end
        end
        by_panel[id]=cells
    end
    return {points=points,missing=missing,diagnostics=diagnostics,feature_completeness=#points/#F.ids,
        valid_fraction=#s.observations>0 and valid/#s.observations or 0,
        coverage_required=s.coverage_required,area_coverage=count/(4*#F.ids),
        covered_area_m2=count,required_area_m2=4*#F.ids,covered_cells=by_panel}
end
-- Evaluator receives separate independent synthetic references, never used by process.
function F.evaluate(product,refs)
    local sum,n=0,0
    for _,p in ipairs(product.points) do
        local ref=refs[p.feature_id]
        if not vec(ref,3) then return {status='invalid',reason='missing_reference'} end
        local d=norm(S.sub(p.enu_m,ref));sum=sum+d*d;n=n+1
    end
    if n<#F.ids then return {status='insufficient',reason='missing_features',missing=product.missing} end
    local rmse=math.sqrt(sum/n)
    if rmse>0.10 then return {status='rejected',reason='rmse_limit',rmse_m=rmse} end
    if product.coverage_required and product.area_coverage<0.90 then return {status='rejected',reason='coverage_limit',rmse_m=rmse} end
    if product.valid_fraction<0.80 then return {status='rejected',reason='image_quality',rmse_m=rmse} end
    return {status='approved',rmse_m=rmse}
end
function F.deliver(s,refs)
    if s.settled then return {status='already_settled',payment=s.payment} end
    local q=F.evaluate(F.process(s),refs)
    if q.status=='approved' then
        s.settled=true;s.payment=400
        q.payment=s.payment
    end
    return q
end
function F.restore(raw)
    local data=J.decode(raw)
    assert((data.schema_version==1 or data.schema_version==2 or data.schema_version==3) and data.contract_id==F.id and type(data.observations)=='table','invalid facade save')
    assert(type(data.settled)=='boolean' and data.payment==(data.settled and 400 or 0),'invalid settlement')
    assert(data.coverage_required==nil or type(data.coverage_required)=='boolean','invalid coverage mode')
    local s=F.new(data.coverage_required)
    if data.schema_version>=2 then
        assert(F.lenses[data.lens],'unknown saved lens')
        s.lens=data.lens
    end
    if data.pose_source~=nil then
        assert(F.pose_sources[data.pose_source],'unknown saved pose source')
        s.pose_source=data.pose_source
    end
    for _,o in ipairs(data.observations) do
        local ok,reason=F.acquire(s,o);assert(ok and reason~='duplicate','invalid saved observation')
    end
    s.settled=data.settled;s.payment=data.payment
    return s
end
