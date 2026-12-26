-- Scientific services: observations in, estimates out. No engine dependencies.
GSA = GSA or {}
local S = {}
GSA.science = S
local null = GSA.codec.null
local function add(a,b) return {a[1]+b[1],a[2]+b[2],a[3]+b[3]} end
local function sub(a,b) return {a[1]-b[1],a[2]-b[2],a[3]-b[3]} end
local function scale(a,s) return {a[1]*s,a[2]*s,a[3]*s} end
local function dot(a,b) local n=0; for i=1,#a do n=n+a[i]*b[i] end; return n end
local function cross(a,b) return {a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1]} end
S.add,S.sub,S.scale = add,sub,scale
S.datum_id='SAO_DATUM_LOCAL_V1'
local origin={500000,7400000,100}
-- MTA XYZ is local right-handed east/north/up, one world unit per metre.
function S.to_engine(enu) return sub(enu,origin) end
function S.from_engine(xyz) return add(xyz,origin) end
function S.heights(enu)
    local p=S.to_engine(enu); local g=10+0.001*p[1]+0.0005*p[2]
    return g,enu[3]-g
end
local function unit(q)
    local n=math.sqrt(dot(q,q)); assert(n>0,'zero quaternion')
    return {q[1]/n,q[2]/n,q[3]/n,q[4]/n}
end
local function rotate(q,v)
    q=unit(q); local u={q[1],q[2],q[3]}
    local t=scale(cross(u,v),2)
    return add(v,add(scale(t,q[4]),cross(u,t)))
end
S.rotate=rotate
-- Hamilton product, xyzw. Applying b first and then a gives a*b.
function S.compose_rotation(a,b)
    local x,y,z,w=a[1],a[2],a[3],a[4]
    local i,j,k,r=b[1],b[2],b[3],b[4]
    return {w*i+x*r+y*k-z*j,w*j-x*k+y*r+z*i,w*k+x*j-y*i+z*r,w*r-x*i-y*j-z*k}
end
local function slerp(a,b,t)
    a,b=unit(a),unit(b)
    local d=dot(a,b)
    if d<0 then b={-b[1],-b[2],-b[3],-b[4]}; d=-d end
    d=math.max(-1,math.min(1,d))
    local w,z
    if d>0.9995 then w,z=1-t,t
    else local th=math.acos(d); w,z=math.sin((1-t)*th)/math.sin(th),math.sin(t*th)/math.sin(th) end
    return unit({w*a[1]+z*b[1],w*a[2]+z*b[2],w*a[3]+z*b[3],w*a[4]+z*b[4]})
end
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function finite_vector(v,n)
    if type(v)~='table' or #v~=n then return false end
    for i=1,n do if not finite(v[i]) then return false end end
    return true
end
function S.transform(input,sensor_time)
    if type(input)~='table' then return nil,'invalid_mount' end
    if not finite_vector(input.lever_arm_body_m,3) or not finite_vector(input.sensor_to_body_xyzw,4) then
        return nil,'invalid_mount'
    end
    local mount_norm=dot(input.sensor_to_body_xyzw,input.sensor_to_body_xyzw)
    if not finite(mount_norm) or mount_norm<=0 then return nil,'invalid_mount' end
    if not finite_vector(input.sensor_point_m,3) then return nil,'invalid_sensor_point' end
    local offset=input.estimated_time_offset_s
    if type(sensor_time)~='number' or type(offset)~='number' then return nil,'outside_trajectory' end
    local t=sensor_time+offset
    -- A NaN defeats both range comparisons and otherwise selects the final pose.
    -- Reject invalid corrected time before interpolation, as in the original ray georeferencer.
    if t~=t or t==math.huge or t==-math.huge then return nil,'outside_trajectory' end
    local tr=input.trajectory
    if type(tr)~='table' or #tr==0 then return nil,'outside_trajectory' end
    -- Match the original trajectory constructor's finite, strictly increasing
    -- pose invariant. Never interpolate across malformed or missing samples.
    local previous,a,b
    for i=1,#tr do
        local pose=tr[i]
        if type(pose)~='table' or not finite(pose.time_s)
            or not finite_vector(pose.position_enu_m,3)
            or not finite_vector(pose.body_to_map_xyzw,4) then return nil,'outside_trajectory' end
        local norm=dot(pose.body_to_map_xyzw,pose.body_to_map_xyzw)
        if not finite(norm) or norm<=0 then return nil,'outside_trajectory' end
        if previous then
            local interval=pose.time_s-previous.time_s
            if not finite(interval) or interval<=0 then return nil,'outside_trajectory' end
        end
        if not b and i>1 and t<=pose.time_s then a,b=previous,pose end
        previous=pose
    end
    if #tr==1 and t==tr[1].time_s then a,b=tr[1],tr[1] end
    if not b or t<tr[1].time_s then return nil,'outside_trajectory' end
    local f=a.time_s==b.time_s and 0 or (t-a.time_s)/(b.time_s-a.time_s)
    local p=add(a.position_enu_m,scale(sub(b.position_enu_m,a.position_enu_m),f))
    local q=slerp(a.body_to_map_xyzw,b.body_to_map_xyzw,f)
    local point=add(p,rotate(q,add(input.lever_arm_body_m,rotate(input.sensor_to_body_xyzw,input.sensor_point_m))))
    if not finite_vector(point,3) then return nil,'outside_trajectory' end
    return point
end
-- The synchronous pulse packet has one timestamp and zero mount time offset.
-- Precompute the same single-pose interpolation and unit quaternions as
-- transform(), while retaining its arithmetic order for every point.
function S.prepare_fixed_pose_transform(pose, lever_arm_body_m, sensor_to_body_xyzw)
    local p = pose.position_enu_m
    local body = unit(slerp(pose.body_to_map_xyzw,pose.body_to_map_xyzw,0))
    local mount = unit(sensor_to_body_xyzw)
    local function apply(q,x,y,z)
        local i,j,k,w=q[1],q[2],q[3],q[4]
        local tx,ty,tz=(j*z-k*y)*2,(k*x-i*z)*2,(i*y-j*x)*2
        return x+(tx*w+(j*tz-k*ty)), y+(ty*w+(k*tx-i*tz)), z+(tz*w+(i*ty-j*tx))
    end
    return function(point)
        local x,y,z=apply(mount,point[1],point[2],point[3])
        x,y,z=apply(body,lever_arm_body_m[1]+x,lever_arm_body_m[2]+y,lever_arm_body_m[3]+z)
        return {p[1]+x,p[2]+y,p[3]+z}
    end
end

function S.rtk(state,p,e)
    assert(type(e.tick)=='number' and e.tick%1==0 and e.tick>=0,'invalid tick')
    assert(not state.tick or e.tick>=state.tick,'nonmonotone tick'); state.tick=e.tick
    local o=e.openness
    if not e.signal_available or o==nil or o==null or o<p.unavailable_below then
        state.since=nil; return {solution='unavailable',dop=null,sigma_m=null}
    end
    assert(o>=0 and o<=1,'invalid openness')
    local solution,sigma='autonomous',p.autonomous_sigma_m
    local linked=e.base_active and e.correction_valid and e.rover_compatible and type(e.horizontal_baseline_m)=='number' and e.horizontal_baseline_m>=0 and e.horizontal_baseline_m<=p.max_horizontal_baseline_m
    if linked and o>=p.float_min_openness then
        solution,sigma='rtk_float',p.float_sigma_m
        if o>=p.fix_min_openness then
            state.since=state.since or e.tick
            if e.tick-state.since>=p.fix_ticks then solution,sigma='rtk_fix',p.fix_sigma_m end
        else state.since=nil end
    else state.since=nil end
    return {solution=solution,dop=1+4*(1-o),sigma_m=sigma}
end
function S.antenna(mark,height) return add(mark,{0,0,height}) end
function S.observe(mark,height,shared,multipath,draw,sigma)
    return add(add(add(S.antenna(mark,height),shared),multipath),scale(draw,sigma))
end
function S.correction(base_mark,height,observed)
    return sub(observed,S.antenna(base_mark,height))
end
function S.reduce(observed,height,correction)
    local p=correction and sub(observed,correction) or observed
    return sub(p,{0,0,height})
end
function S.setup(state,m,e)
    assert(not state.tick or e.tick>=state.tick,'nonmonotone setup'); state.tick=e.tick
    if state.active then return {state='active',reason=null} end
    local reason
    if not e.safe_zone then reason='unsafe_zone'
    elseif not e.sunlit then reason='no_sunlight'
    elseif not e.on_foot then reason='on_foot_required'
    elseif not e.have_kit then reason='equipment_missing'
    elseif e.distance_m>m.base_radius_m then reason='outside_mark'
    elseif e.command=='abort' then reason='aborted' end
    if reason then state.since=nil; return {state='idle',reason=reason} end
    if e.command=='start' and not state.since then state.since=e.tick end
    if state.since and e.tick-state.since>=m.setup_ticks then
        state.active=true
        return {state='active',reason=null}
    end
    return {state=state.since and 'setting_up' or 'idle',reason=null}
end
function S.qc(m,refs,shots,controls)
    local needed,by_id,latest={}, {}, {}
    for _,id in ipairs(m.checkpoint_ids) do needed[id]=true end
    for _,s in ipairs(shots) do
        if by_id[s.shot_id] then
            assert(GSA.codec.encode(by_id[s.shot_id])==GSA.codec.encode(s),'conflicting shot ID')
        else
            by_id[s.shot_id]=s
            if needed[s.mark_id] then latest[s.mark_id]=s end
        end
    end
    local function finite3(v)
        if type(v)~='table' or #v~=3 then return false end
        for i=1,3 do
            local x=v[i]
            if type(x)~='number' or x~=x or math.abs(x)==math.huge then return false end
        end
        return true
    end
    local n,sum=0,0
    local seen_ref,invalid_ref,invalid_measurement={},nil,false
    for _,r in ipairs(refs) do
        local id=r.mark_id
        local s=latest[id]
        if type(id)~='string' or id=='' or not finite3(r.enu_m) then
            invalid_ref=invalid_ref or 'invalid_checkpoint_reference'
        elseif seen_ref[id] then
            invalid_ref=invalid_ref or 'duplicate_checkpoint_reference'
        else
            seen_ref[id]=true
            if needed[id] and s then
                if not finite3(s.mark_enu_m) then invalid_measurement=true
                else local d=sub(s.mark_enu_m,r.enu_m); sum=sum+dot(d,d); n=n+1 end
            end
        end
    end
    local out={completeness=n/#m.checkpoint_ids,rmse_3d_m=null,reason=null}
    for _,id in ipairs(controls) do
        if needed[id] then out.status='invalid'; out.reason='checkpoint_used_as_control'; return out end
    end
    if invalid_ref or invalid_measurement then
        out.status='invalid'; out.reason=invalid_ref or 'invalid_checkpoint_measurement'; return out
    end
    if n<#m.checkpoint_ids or n<3 then out.status='insufficient'; out.reason='missing_checkpoints'; return out end
    out.rmse_3d_m=math.sqrt(sum/n)
    if out.rmse_3d_m>m.max_rmse_3d_m then out.status='rejected';out.reason='rmse_limit'
    else out.status='approved' end
    return out
end
function S.facades(x)
    local function clip(v) return math.max(0,math.min(1,v)) end
    local q=(clip((x.area_coverage-0.90)/0.08)+clip((x.valid_image_fraction-0.80)/0.18))/2
    local ok=x.area_coverage>=0.90 and x.valid_image_fraction>=0.80 and x.privacy_redacted and x.all_required_features and x.format_valid
    return {status=ok and 'approved' or 'rejected',quality_margin=q,stars=ok and 3+math.floor(2*q+1e-9) or 0,payment_coords=ok and math.floor(x.base_coords*(0.8+0.2*q)*(1-x.late_penalty)+1e-9) or 0}
end
