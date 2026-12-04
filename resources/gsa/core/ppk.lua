-- Post-processed kinematic trajectory (MMS-03). Without a correction
-- network the rover's GNSS fixes carry a slowly varying common-mode error
-- (atmosphere, orbits, clocks) of the order of a metre. A base receiver
-- logging on a known mark sees the same error; differencing time-matched
-- base and rover observations removes it. PPK reruns the navigation filter
-- (N.apply, the live code) on the logged raw measurements with corrected
-- fixes, then smooths it backwards (Rauch-Tung-Striebel). Nothing is drawn
-- again: the rerun reads the log only. A rover fix is corrected only when
-- base epochs logged on both sides of it exist and lie in the past; the
-- other fixes stay autonomous, with autonomous sigmas.
--
-- Approximations: the common-mode error is a fixed sum of sinusoids of the
-- server clock (periods 37-211 s, about 0.7 m horizontal and 1.1 m vertical
-- at most) and is identical at base and rover (short baselines, no
-- ionospheric gradient); base noise is a deterministic draw per base epoch.
local N,S=GSA.navigation,GSA.science
local G={}
GSA.ppk=G

G.autonomous={sigma_h=1.0,sigma_v=1.5}
-- Rover noise and base noise add: about 0.028 m horizontal, 0.042 m vertical.
G.corrected={sigma_h=0.03,sigma_v=0.045}
G.base_period_ms=1000
G.base_noise={h=0.02,v=0.03}
G.max_setup_m=2

local TWO_PI=2*math.pi
local terms={
    {{0.55,173,1.1},{0.25,61,0.4}},
    {{0.45,211,2.0},{0.20,47,0.9}},
    {{0.85,131,0.3},{0.30,37,1.7}},
}
-- Common-mode error at server time t_s, east/north/up metres.
function G.common(t_s)
    local e={}
    for i=1,3 do
        local v=0
        for _,k in ipairs(terms[i]) do v=v+k[1]*math.sin(TWO_PI*t_s/k[2]+k[3]) end
        e[i]=v
    end
    return e
end
-- What the rover's receiver reports, for N.sense.
function G.rover(t_s)
    return {error=G.common(t_s),sigma_h=G.autonomous.sigma_h,sigma_v=G.autonomous.sigma_v}
end
-- A base set up on the contract's mark at server time start_ms. It logs
-- until last_ms, which the server advances while the session lasts and saves.
function G.base(start_ms)
    return {start_ms=start_ms,last_ms=start_ms}
end
function G.valid_base(b)
    return type(b)=='table' and type(b.start_ms)=='number' and b.start_ms%1==0 and b.start_ms>=0
        and type(b.last_ms)=='number' and b.last_ms%1==0 and b.last_ms>=b.start_ms
end
-- Base epoch k: measured minus known, i.e. the correction it broadcasts.
local function baseCorrection(base,k)
    local tb=base.start_ms+k*G.base_period_ms
    local g=N.rng(base.start_ms*7+k*104729+13)
    local c=G.common(tb/1000)
    return {c[1]+g.normal()*G.base_noise.h,c[2]+g.normal()*G.base_noise.h,c[3]+g.normal()*G.base_noise.v}
end
-- Correction for a rover fix at t_ms, interpolated between the base epochs
-- around it; nil when the base was not logging on both sides of it.
function G.correction(base,t_ms)
    if not base or t_ms<base.start_ms then return nil end
    local k=math.floor((t_ms-base.start_ms)/G.base_period_ms)
    local t0=base.start_ms+k*G.base_period_ms
    local t1=t0+G.base_period_ms
    if t1>base.last_ms then return nil end
    local a,b=baseCorrection(base,k),baseCorrection(base,k+1)
    local f=(t_ms-t0)/G.base_period_ms
    return {a[1]+(b[1]-a[1])*f,a[2]+(b[2]-a[2])*f,a[3]+(b[3]-a[3])*f}
end

local M=N.matrix
local function axesOf(row)
    local q={row[5]/1e6,row[6]/1e6,row[7]/1e6,row[8]/1e6}
    local y=S.rotate(q,{0,1,0})
    return {forward=S.rotate(q,{1,0,0}),right={-y[1],-y[2],-y[3]},up=S.rotate(q,{0,0,1})}
end
-- Smooth one segment of filter history in place (Rauch-Tung-Striebel).
local function smooth(h,first,last)
    for k=last-1,first,-1 do
        local nxt=h[k+1].prior
        local F=M.identity(6)
        for i=1,3 do F[i][i+3]=nxt.dt end
        local inv=M.inverse(nxt.P)
        if inv then
            local C=M.mul(M.mul(h[k].P,M.transpose(F)),inv)
            local dx={}
            for i=1,6 do dx[i]=h[k+1].x[i]-nxt.x[i] end
            for i=1,6 do
                local v=0
                for j=1,6 do v=v+C[i][j]*dx[j] end
                h[k].x[i]=h[k].x[i]+v
            end
            local dP={}
            for i=1,6 do dP[i]={} for j=1,6 do dP[i][j]=h[k+1].P[i][j]-nxt.P[i][j] end end
            local add=M.mul(M.mul(C,dP),M.transpose(C))
            for i=1,6 do for j=1,6 do h[k].P[i][j]=h[k].P[i][j]+add[i][j] end end
        end
    end
end
local function mm(x) return math.floor(x*1000+0.5) end
-- Rerun the trajectory of a LiDAR session s from its raw log. Returns new
-- trajectory rows (attitude kept, position and sigma replaced; samples
-- before the rerun filter has a fix are left out) and the fix counts.
-- forward_only skips the smoother (for comparison).
function G.trajectory(s,base,forward_only)
    assert(s.raw and #s.raw==#s.trajectory,'no raw navigation log')
    local nav={samples={},history={}}
    local paired,unpaired=0,0
    local index={}
    for i,row in ipairs(s.raw) do
        local tr=s.trajectory[i]
        local m={t=row[1]/1000,accel={row[2]/1000,row[3]/1000,row[4]/1000},axes=axesOf(tr)}
        if row[6]>=0 then m.speed,m.slip=row[5]/1000,row[6]/1000 end
        if row[7] then
            local fix={row[7]/1000,row[8]/1000,row[9]/1000}
            local c=G.correction(base,row[1])
            if c then
                m.fix={fix[1]-c[1],fix[2]-c[2],fix[3]-c[3]}
                m.fix_h,m.fix_v=G.corrected.sigma_h,G.corrected.sigma_v
                paired=paired+1
            else
                m.fix,m.fix_h,m.fix_v=fix,G.autonomous.sigma_h,G.autonomous.sigma_v
                unpaired=unpaired+1
            end
        end
        local before=#nav.history
        N.apply(nav,m)
        if #nav.history>before then index[#nav.history]=i end
    end
    -- Segments start where the rerun filter (re)initialised: no prediction.
    local h=nav.history
    local first=1
    for k=2,#h+1 do
        if k>#h or not h[k].prior then
            if not forward_only then smooth(h,first,k-1) end
            first=k
        end
    end
    local rows={}
    for k,state in ipairs(h) do
        local tr=s.trajectory[index[k]]
        local sigma=math.sqrt(state.P[1][1]+state.P[2][2]+state.P[3][3])
        rows[#rows+1]={tr[1],mm(state.x[1]),mm(state.x[2]),mm(state.x[3]),tr[5],tr[6],tr[7],tr[8],mm(sigma)}
    end
    return rows,{paired=paired,unpaired=unpaired}
end
-- The session as processing sees it with the PPK trajectory.
function G.session(s,base)
    local rows,stats=G.trajectory(s,base)
    local view={}
    for k,v in pairs(s) do view[k]=v end
    view.trajectory=rows
    view.pose_source=s.pose_source..'+ppk'
    return view,stats
end
