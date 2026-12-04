-- Profiler calibration (MMS-04, Gate D first slice). Pure Lua.
-- Estimates boresight (roll, pitch, yaw about the sensor's forward, left and
-- up axes), the forward lever-arm correction and the sensor time offset from
-- point-to-plane residuals on declared control planes. Lateral and vertical
-- lever arms are surveyed and fixed. Raw returns are never altered: products
-- are regenerated with the estimated calibration. Truth is never read here.
GSA=GSA or {}
local B={}
GSA.calibration=B
local S,L,Q,K,N=GSA.science,GSA.lidar,GSA.quality,GSA.contracts,GSA.navigation
local add,sub,scale=S.add,S.sub,S.scale
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
local function cross(a,b) return {a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1]} end

B.names={'roll','pitch','yaw','lever_forward','time_offset'}
-- Largest acceptable 1-sigma uncertainty per parameter (rad, rad, rad, m, s).
B.max_std={0.001,0.001,0.0005,0.01,0.002}
B.max_heldout_rmse_m=0.02
B.min_passes=3
B.min_heldout_points=50
B.fit_points=2000

local function axisAngle(axis,angle)
    local h=math.sin(angle/2)
    return {axis[1]*h,axis[2]*h,axis[3]*h,math.cos(angle/2)}
end
local ex,ey,ez={1,0,0},{0,1,0},{0,0,1}
-- Mounting for parameters theta relative to the nominal profiler mount.
function B.mount(theta,id)
    local base=L.profiler
    local boresight=S.compose_rotation(axisAngle(ez,theta[3]),
        S.compose_rotation(axisAngle(ey,theta[2]),axisAngle(ex,theta[1])))
    return {id=id or 'estimated',lever_body_m={base.lever_body_m[1]+theta[4],base.lever_body_m[2],base.lever_body_m[3]},
        sensor_to_body_xyzw=S.compose_rotation(base.sensor_to_body_xyzw,boresight),time_offset_s=theta[5]}
end

local function matrix(q)
    local x,y,z,w=q[1],q[2],q[3],q[4]
    local n=math.sqrt(x*x+y*y+z*z+w*w);x,y,z,w=x/n,y/n,z/n,w/n
    return {{1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)},
        {2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)},
        {2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)}}
end
local function apply(m,v)
    return {m[1][1]*v[1]+m[1][2]*v[2]+m[1][3]*v[3],m[2][1]*v[1]+m[2][2]*v[2]+m[2][3]*v[3],
        m[3][1]*v[1]+m[3][2]*v[2]+m[3][3]*v[3]}
end
-- Pose at time t (ms) on the recorded trajectory, with velocity (m/s).
local function poseAt(tr,t)
    local lo,hi=1,#tr
    if hi<1 or t<tr[1].t or t>tr[hi].t then return nil end
    while hi-lo>1 do
        local mid=math.floor((lo+hi)/2)
        if tr[mid].t<=t then lo=mid else hi=mid end
    end
    local a,b=tr[lo],tr[hi]
    if b.t-a.t>L.max_gap_ms then return nil end
    local f=b.t==a.t and 0 or (t-a.t)/(b.t-a.t)
    local v=b.t==a.t and {0,0,0} or scale(sub(b.position,a.position),1000/(b.t-a.t))
    return add(a.position,scale(sub(b.position,a.position),f)),
        matrix(S.slerp(a.body_to_map_xyzw,b.body_to_map_xyzw,f)),v
end

-- Control planes: the contract's panels at the declared reference centres.
function B.planes(contract,refs)
    local out={}
    for _,p in ipairs(contract.panels) do
        local n,h=Q.axes(Q.normals[p.facing])
        out[#out+1]={id=p.id,center=refs[p.id],normal=n,h=h}
    end
    return out
end
-- Raw returns grouped by pass (one per profiler switch-on), renumbered 1..n
-- over the passes that produced returns.
local function returns(s)
    local out,pass,last={},0,nil
    for _,line in ipairs(s.lines) do
        if line.p~=last then pass=pass+1;last=line.p end
        for _,r in ipairs(line.r) do
            out[#out+1]={t=line.t,s=scale(L.direction(r[1]),r[2]/1000),pass=pass}
        end
    end
    return out,pass
end
function B.passes(s)
    local _,n=returns({lines=s.lines})
    return n
end
-- Point and analytic Jacobian (5 columns) for one return at theta.
local function point(tr,o,theta)
    local p,R,v=poseAt(tr,o.t+theta[5]*1000)
    if not p then return nil end
    local qx,qy,qz=axisAngle(ex,theta[1]),axisAngle(ey,theta[2]),axisAngle(ez,theta[3])
    local s1=S.rotate(qx,o.s)
    local s2=S.rotate(qy,s1)
    local s3=S.rotate(qz,s2)
    local base=L.profiler.lever_body_m
    local body=add({base[1]+theta[4],base[2],base[3]},s3)
    local x=add(p,apply(R,body))
    local J={apply(R,S.rotate(qz,S.rotate(qy,cross(ex,s1)))),apply(R,S.rotate(qz,cross(ey,s2))),
        apply(R,cross(ez,s3)),apply(R,ex),v}
    return x,J
end
local function row(x,J,o,plane)
    local n=plane.normal
    return {r=dot(sub(x,plane.center),n),j={dot(n,J[1]),dot(n,J[2]),dot(n,J[3]),dot(n,J[4]),dot(n,J[5])},o=o,plane=plane}
end
-- Associate returns with a control plane: within gate of the plane, inside its extent.
local function associate(tr,obs,theta,planes,gate)
    local rows={}
    for _,o in ipairs(obs) do
        local x,J=point(tr,o,theta)
        if x then
            for _,pl in ipairs(planes) do
                local r=sub(x,pl.center)
                if math.abs(dot(r,pl.normal))<=gate and math.abs(dot(r,pl.h))<=0.95 and math.abs(r[3])<=0.95 then
                    rows[#rows+1]=row(x,J,o,pl);break
                end
            end
        end
    end
    return rows
end
local function reevaluate(tr,rows,theta)
    local out={}
    for _,old in ipairs(rows) do
        local x,J=point(tr,old.o,theta)
        if x then out[#out+1]=row(x,J,old.o,old.plane) end
    end
    return out
end
local function rms(rows)
    if #rows==0 then return nil end
    local sum=0
    for _,row in ipairs(rows) do sum=sum+row.r*row.r end
    return math.sqrt(sum/#rows)
end
-- Symmetric eigen-decomposition (cyclic Jacobi): values and column vectors.
function B.eigen(A)
    local n=#A
    local a,v={},{}
    for i=1,n do
        a[i],v[i]={},{}
        for j=1,n do a[i][j]=A[i][j];v[i][j]=i==j and 1 or 0 end
    end
    for _=1,60 do
        local off=0
        for i=1,n do for j=i+1,n do off=off+a[i][j]^2 end end
        if off<1e-30 then break end
        for p=1,n-1 do for q=p+1,n do
            if a[p][q]~=0 then
                local theta=(a[q][q]-a[p][p])/(2*a[p][q])
                local t=(theta>=0 and 1 or -1)/(math.abs(theta)+math.sqrt(theta*theta+1))
                local c=1/math.sqrt(t*t+1);local sn=t*c
                for k=1,n do local x,y=a[k][p],a[k][q];a[k][p],a[k][q]=c*x-sn*y,sn*x+c*y end
                for k=1,n do local x,y=a[p][k],a[q][k];a[p][k],a[q][k]=c*x-sn*y,sn*x+c*y end
                for k=1,n do local x,y=v[k][p],v[k][q];v[k][p],v[k][q]=c*x-sn*y,sn*x+c*y end
            end
        end end
    end
    local values={}
    for i=1,n do values[i]=a[i][i] end
    return values,v
end
-- Parameters in poorly determined directions: eigenvectors of the normal
-- matrix scaled by the acceptable uncertainty whose eigenvalue is below one
-- (1-sigma larger than acceptable along that combination).
local function weakParameters(H,sigma)
    local D,Hs={},{}
    for i=1,5 do D[i]=B.max_std[i]/sigma end
    for i=1,5 do Hs[i]={} for k=1,5 do Hs[i][k]=H[i][k]*D[i]*D[k] end end
    local values,vectors=B.eigen(Hs)
    local weak,seen={},{}
    for k=1,5 do
        if values[k]<1 then
            for i=1,5 do
                if math.abs(vectors[i][k])>=0.3 and not seen[i] then seen[i]=true;weak[#weak+1]=B.names[i] end
            end
        end
    end
    local ordered={}
    for i=1,5 do if seen[i] then ordered[#ordered+1]=B.names[i] end end
    return ordered
end

-- Gauss-Newton on fixed plane assignments; returns theta and the normal matrix.
local function solve(tr,rows,theta)
    local H
    for _=1,10 do
        H={}
        local g={0,0,0,0,0}
        for i=1,5 do H[i]={0,0,0,0,0} end
        for _,row in ipairs(rows) do
            for i=1,5 do
                g[i]=g[i]+row.j[i]*row.r
                for k=1,5 do H[i][k]=H[i][k]+row.j[i]*row.j[k] end
            end
        end
        local inv=N.matrix.inverse(H)
        if not inv then return theta,H,nil end
        local step,size={},0
        for i=1,5 do
            local d=0
            for k=1,5 do d=d-inv[i][k]*g[k] end
            step[i]=d;size=math.max(size,math.abs(d)/B.max_std[i])
        end
        -- Steps are bounded to a physically plausible mounting error.
        if size>1e4 then return theta,H,nil end
        for i=1,5 do theta[i]=theta[i]+step[i] end
        rows=reevaluate(tr,rows,theta)
        if size<1e-3 then break end
    end
    return theta,H,rows
end

-- Calibrate from a raw LiDAR session on control planes. Fits every pass but
-- the last; the last pass is held out to validate the estimate.
function B.calibrate(s,planes)
    local tr={}
    for i,row in ipairs(s.trajectory) do tr[i]=L.sample(row) end
    local obs,passes=returns(s)
    local q={passes=passes,returns=#obs,status='insufficient'}
    if passes<B.min_passes then q.reason='need_passes';return q end
    local fit,held={},{}
    for _,o in ipairs(obs) do
        if o.pass==passes then held[#held+1]=o else fit[#fit+1]=o end
    end
    -- A deterministic subset bounds the solve cost.
    local stride=math.max(1,math.ceil(#fit/B.fit_points))
    local subset={}
    for i=1,#fit,stride do subset[#subset+1]=fit[i] end
    local theta={0,0,0,0,0}
    local rows=associate(tr,subset,theta,planes,0.6)
    q.fit_points=#rows
    -- Associated returns per control plane, for the HUD.
    q.counts={}
    for _,r in ipairs(rows) do q.counts[r.plane.id]=(q.counts[r.plane.id] or 0)+1 end
    if #rows<20 then q.reason='no_control_returns';return q end
    local nominal=associate(tr,held,theta,planes,0.6)
    q.nominal_heldout_rmse_m=rms(nominal)
    if #nominal<B.min_heldout_points then q.reason='heldout_too_small';return q end
    local H
    theta,H,rows=solve(tr,rows,theta)
    -- Re-associate with the estimate, then refine on the cleaner set.
    if rows then
        rows=associate(tr,subset,theta,planes,0.15)
        if #rows>=20 then theta,H,rows=solve(tr,rows,theta) else rows=nil end
    end
    q.status='rejected'
    local inv=rows and N.matrix.inverse(H)
    local sigma=math.max(L.profiler.range_sigma_m,rows and rms(rows) or 0)
    q.std={}
    for i=1,5 do
        local var=inv and inv[i][i]*sigma*sigma
        q.std[i]=(var and var>=0) and math.sqrt(var) or math.huge
    end
    q.weak=weakParameters(H,sigma)
    if #q.weak>0 then q.reason='unobservable';return q end
    q.estimate=theta
    q.fit_rmse_m=rms(rows)
    local check=associate(tr,held,theta,planes,0.15)
    q.heldout_points=#check
    q.heldout_rmse_m=rms(check)
    if #check<B.min_heldout_points then q.reason='heldout_too_small';return q end
    if q.heldout_rmse_m>B.max_heldout_rmse_m then q.reason='heldout_residual';return q end
    q.status='approved'
    return q
end
-- Held-out agreement near the range noise (1 cm) is excellent.
local function settle(s,q)
    if q.status=='approved' then
        q.settlement=K.settlement(K.get(s.contract_id),{{value=q.heldout_rmse_m,limit=B.max_heldout_rmse_m,
            excellent=L.profiler.range_sigma_m}})
    end
    return q
end
function B.evaluate(s,refs)
    local c=K.get(s.contract_id)
    assert(c and c.product=='calibration','not a calibration contract')
    return settle(s,B.calibrate(s,B.planes(c,refs)))
end
function B.deliver(s,refs)
    if s.settled then return {status='already_settled',payment=s.payment} end
    local q=B.evaluate(s,refs)
    if q.status=='approved' then
        s.settled=true;s.payment=q.settlement.payment;s.stars=q.settlement.stars
        q.payment=s.payment
    end
    return q
end
