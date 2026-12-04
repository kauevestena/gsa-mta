-- Integrated navigation teaching filter (MMS-03, first slice). Pure Lua.
-- Six states: ENU position and velocity. Acceleration is a known input
-- (gravity-compensated specific force in ENU, i.e. attitude is supplied by
-- the caller and is explicitly ideal). Updates: GNSS position, DMI along-track
-- speed with slip-dependent variance, non-holonomic constraint (no sideways or
-- vertical wheel motion) and zero-velocity update with explicit eligibility.
-- The filter never sees truth: callers pass only measurements.
local N={}
GSA=GSA or {}
GSA.navigation=N

-- Teaching unit profile (approximate MEMS grade, documented, not calibrated):
-- RTK-grade GNSS fixes at 1 Hz, accelerometer bias of a few mg, wheel speed
-- and non-holonomic pseudo-measurements at the 5 Hz navigation rate.
N.unit={gnss_h_m=0.02,gnss_v_m=0.03,gnss_period_s=1,accel_noise=0.05,accel_bias_max=0.015,
    process_accel=0.08,dmi_mps=0.05,nhc_mps=0.05,zupt_mps=0.01,
    stationary_samples=5,stationary_speed=0.05,stationary_accel=0.25}
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function zeros(r,c)
    local m={}
    for i=1,r do m[i]={} for j=1,c do m[i][j]=0 end end
    return m
end
local function identity(n) local m=zeros(n,n) for i=1,n do m[i][i]=1 end return m end
local function mul(a,b)
    local r,c,k=#a,#b[1],#b
    local m=zeros(r,c)
    for i=1,r do for j=1,c do
        local v=0
        for t=1,k do v=v+a[i][t]*b[t][j] end
        m[i][j]=v
    end end
    return m
end
local function transpose(a)
    local m=zeros(#a[1],#a)
    for i=1,#a do for j=1,#a[1] do m[j][i]=a[i][j] end end
    return m
end
local function add(a,b)
    local m=zeros(#a,#a[1])
    for i=1,#a do for j=1,#a[1] do m[i][j]=a[i][j]+b[i][j] end end
    return m
end
-- Gauss-Jordan inverse with partial pivoting (measurement sizes are <= 3).
local function inverse(a)
    local n=#a
    local m=zeros(n,2*n)
    for i=1,n do for j=1,n do m[i][j]=a[i][j] end;m[i][n+i]=1 end
    for col=1,n do
        local pivot=col
        for r=col+1,n do if math.abs(m[r][col])>math.abs(m[pivot][col]) then pivot=r end end
        if math.abs(m[pivot][col])<1e-300 then return nil end
        m[col],m[pivot]=m[pivot],m[col]
        local d=m[col][col]
        for j=1,2*n do m[col][j]=m[col][j]/d end
        for r=1,n do
            if r~=col and m[r][col]~=0 then
                local f=m[r][col]
                for j=1,2*n do m[r][j]=m[r][j]-f*m[col][j] end
            end
        end
    end
    local out=zeros(n,n)
    for i=1,n do for j=1,n do out[i][j]=m[i][n+j] end end
    return out
end
N.matrix={mul=mul,transpose=transpose,inverse=inverse,identity=identity}

-- Initialise from a first position fix. Velocity is unknown until observed.
function N.new(time_s,position,sigma_p,sigma_v)
    assert(finite(time_s) and type(position)=='table' and #position==3,'invalid initial fix')
    local s={time_s=time_s,x={position[1],position[2],position[3],0,0,0},P=zeros(6,6),updates=0}
    for i=1,3 do s.P[i][i]=(sigma_p[i] or sigma_p[1])^2;s.P[i+3][i+3]=sigma_v^2 end
    return s
end
-- Constant-acceleration propagation over dt with white acceleration noise.
function N.predict(s,time_s,accel,sigma_acc)
    local dt=time_s-s.time_s
    assert(finite(dt) and dt>=0,'non-monotone navigation time')
    if dt==0 then return s end
    accel=accel or {0,0,0}
    local x=s.x
    for i=1,3 do
        x[i]=x[i]+x[i+3]*dt+0.5*accel[i]*dt*dt
        x[i+3]=x[i+3]+accel[i]*dt
    end
    local F=identity(6)
    for i=1,3 do F[i][i+3]=dt end
    local P=mul(mul(F,s.P),transpose(F))
    local q=(sigma_acc or 0)^2
    for i=1,3 do
        P[i][i]=P[i][i]+q*dt^4/4
        P[i][i+3]=P[i][i+3]+q*dt^3/2
        P[i+3][i]=P[i+3][i]+q*dt^3/2
        P[i+3][i+3]=P[i+3][i+3]+q*dt^2
    end
    s.P=P;s.time_s=time_s
    return s
end
-- Generic linear update in Joseph form. z,H,R are a vector, an m x 6 matrix
-- and an m x m covariance. Returns the innovation for diagnostics.
function N.update(s,z,H,R)
    local m=#z
    local Ht=transpose(H)
    local S=add(mul(mul(H,s.P),Ht),R)
    local Si=inverse(S)
    if not Si then return nil,'singular_innovation' end
    local K=mul(mul(s.P,Ht),Si)
    local innovation={}
    for i=1,m do
        local hx=0
        for j=1,6 do hx=hx+H[i][j]*s.x[j] end
        innovation[i]=z[i]-hx
    end
    for i=1,6 do
        local dx=0
        for j=1,m do dx=dx+K[i][j]*innovation[j] end
        s.x[i]=s.x[i]+dx
    end
    local KH=mul(K,H)
    local I_KH=zeros(6,6)
    for i=1,6 do for j=1,6 do I_KH[i][j]=(i==j and 1 or 0)-KH[i][j] end end
    s.P=add(mul(mul(I_KH,s.P),transpose(I_KH)),mul(mul(K,R),transpose(K)))
    s.updates=s.updates+1
    return innovation
end
local function diag(values)
    local m=zeros(#values,#values)
    for i,v in ipairs(values) do m[i][i]=v end
    return m
end
function N.gnss(s,position,sigma_h,sigma_v)
    local H=zeros(3,6)
    for i=1,3 do H[i][i]=1 end
    return N.update(s,position,H,diag({sigma_h^2,sigma_h^2,sigma_v^2}))
end
-- Odometer variance grows with a declared slip indicator in [0,1].
function N.dmi_sigma(sigma,slip)
    slip=math.max(0,math.min(1,slip or 0))
    return sigma*(1+9*slip)
end
-- Along-track speed measured by a wheel sensor; forward is a unit ENU vector.
function N.dmi(s,speed,forward,sigma,slip)
    local H=zeros(1,6)
    for i=1,3 do H[1][i+3]=forward[i] end
    return N.update(s,{speed},H,diag({N.dmi_sigma(sigma,slip)^2}))
end
-- A wheeled platform does not move sideways or vertically in its own frame.
function N.nhc(s,right,up,sigma)
    local H=zeros(2,6)
    for i=1,3 do H[1][i+3]=right[i];H[2][i+3]=up[i] end
    return N.update(s,{0,0},H,diag({sigma^2,sigma^2}))
end
function N.zupt(s,sigma)
    local H=zeros(3,6)
    for i=1,3 do H[i][i+3]=1 end
    return N.update(s,{0,0,0},H,diag({sigma^2,sigma^2,sigma^2}))
end
-- ZUPT eligibility: every recent sample shows near-zero wheel speed and
-- acceleration, over at least `count` samples. Never inferred from truth.
function N.stationary(samples,count,max_speed,max_accel)
    if #samples<count then return false end
    for i=#samples-count+1,#samples do
        local sample=samples[i]
        if not sample.speed or math.abs(sample.speed)>max_speed then return false end
        local a=sample.accel
        if math.sqrt(a[1]^2+a[2]^2+a[3]^2)>max_accel then return false end
    end
    return true
end
function N.position(s) return {s.x[1],s.x[2],s.x[3]} end
function N.velocity(s) return {s.x[4],s.x[5],s.x[6]} end
function N.sigma_h(s) return math.sqrt(s.P[1][1]+s.P[2][2]) end
function N.sigma_3d(s) return math.sqrt(s.P[1][1]+s.P[2][2]+s.P[3][3]) end
-- Extrapolate a copy to a later time without changing the filter.
function N.at(s,time_s)
    local c={time_s=s.time_s,x={},P={},updates=s.updates}
    for i=1,6 do c.x[i]=s.x[i];c.P[i]={} for j=1,6 do c.P[i][j]=s.P[i][j] end end
    if time_s>c.time_s then N.predict(c,time_s,{0,0,0},0) end
    return c
end

-- One 5 Hz filter step from measurements alone, live or rerun from a log.
-- m: t (s), accel (measured ENU specific force minus gravity), speed and slip
-- from the wheel (nil speed: no reading), axes (forward/right/up ENU unit
-- vectors from the platform attitude) and an optional GNSS fix with its
-- horizontal and vertical sigmas. With nav.history set, each step keeps the
-- filtered state and the prediction it came from, for smoothing.
local function copyState(f)
    local x,P={},{}
    for i=1,6 do x[i]=f.x[i];P[i]={} for j=1,6 do P[i][j]=f.P[i][j] end end
    return x,P
end
function N.apply(nav,m)
    local u=N.unit
    local t=m.t
    local f=nav.filter
    -- A sampling gap (server stall, clock wrap) invalidates the motion model:
    -- reinitialise from the next GNSS fix rather than trust the extrapolation.
    if f and (t<=f.time_s or t-f.time_s>0.5) then nav.filter=nil;nav.accel=nil;f=nil end
    -- Abrupt manoeuvres (crashes, hard braking) break the constant-acceleration
    -- assumption: inflate process noise with the change in measured acceleration.
    local jerk=0
    if nav.accel then for i=1,3 do jerk=jerk+(m.accel[i]-nav.accel[i])^2 end end
    nav.accel=m.accel
    local prior
    if f then
        local dt=t-f.time_s
        N.predict(f,t,m.accel,u.process_accel+0.5*math.sqrt(jerk))
        if nav.history then prior={dt=dt};prior.x,prior.P=copyState(f) end
    end
    local speed
    if f and m.axes and m.speed then
        speed=m.speed
        N.dmi(f,speed,m.axes.forward,u.dmi_mps,m.slip)
        N.nhc(f,m.axes.right,m.axes.up,u.nhc_mps)
    end
    nav.samples[#nav.samples+1]={speed=speed,accel=m.accel}
    if #nav.samples>10 then table.remove(nav.samples,1) end
    if f and N.stationary(nav.samples,u.stationary_samples,u.stationary_speed,u.stationary_accel) then
        N.zupt(f,u.zupt_mps)
    end
    if m.fix then
        if f then N.gnss(f,m.fix,m.fix_h,m.fix_v)
        else nav.filter=N.new(t,m.fix,{m.fix_h,m.fix_h,m.fix_v},1) end
    end
    if nav.history and nav.filter then
        local h={t=t,prior=prior}
        h.x,h.P=copyState(nav.filter)
        nav.history[#nav.history+1]=h
    end
    return nav.filter
end

-- The synthetic teaching unit, one 5 Hz step at a time. Truth (velocity,
-- vehicle axes, position) is read here only to synthesize measurements:
-- accelerometer with a constant bias, wheel speed, the non-holonomic
-- constraint, ZUPT when the measurements look stationary, and 1 Hz GNSS
-- fixes outside outages. The filter sees the measurements alone. An optional
-- gnss={error={e,n,u},sigma_h,sigma_v} adds a common-mode error to every fix
-- (an autonomous receiver without corrections) and declares its sigmas.
function N.sensor(seed)
    local g=N.rng(seed)
    local b=N.unit.accel_bias_max
    return {rng=g,samples={},bias={(2*g.uniform()-1)*b,(2*g.uniform()-1)*b,(2*g.uniform()-1)*b}}
end
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
function N.sense(nav,t,v,axes,position,outage,gnss)
    local u,g=N.unit,nav.rng
    local accel={0,0,0}
    if nav.last and t>nav.last.t and t-nav.last.t<=0.5 then
        for i=1,3 do accel[i]=(v[i]-nav.last.v[i])/(t-nav.last.t) end
    end
    nav.last={t=t,v=v}
    local measured={}
    for i=1,3 do measured[i]=accel[i]+nav.bias[i]+g.normal()*u.accel_noise end
    -- The wheel is read only while the filter runs on (as N.apply decides).
    local f=nav.filter
    local running=f and t>f.time_s and t-f.time_s<=0.5
    local speed,slip
    if running and axes then
        local along,side=dot(v,axes.forward),dot(v,axes.right)
        slip=math.min(1,math.abs(side)/math.max(math.abs(along),1))
        speed=along+g.normal()*u.dmi_mps
    end
    nav.outage=outage
    local fix
    if not outage and (not nav.fixTime or t-nav.fixTime>=u.gnss_period_s or t<nav.fixTime) then
        local q=position
        local e=gnss and gnss.error or {0,0,0}
        fix={q[1]+e[1]+g.normal()*u.gnss_h_m,q[2]+e[2]+g.normal()*u.gnss_h_m,q[3]+e[3]+g.normal()*u.gnss_v_m}
        nav.fixTime=t
    end
    local m={t=t,accel=measured,speed=speed,slip=slip,axes=axes,fix=fix,
        fix_h=gnss and gnss.sigma_h or u.gnss_h_m,fix_v=gnss and gnss.sigma_v or u.gnss_v_m}
    nav.measured=m
    return N.apply(nav,m)
end

-- Deterministic Park-Miller generator; exact in double precision on Lua 5.1.
function N.rng(seed)
    local state=math.floor(math.abs(seed or 1))%2147483646+1
    local spare
    local g={}
    function g.uniform()
        state=(state*16807)%2147483647
        return state/2147483647
    end
    function g.normal()
        if spare then local v=spare;spare=nil;return v end
        local u1,u2=g.uniform(),g.uniform()
        local r=math.sqrt(-2*math.log(u1))
        spare=r*math.sin(2*math.pi*u2)
        return r*math.cos(2*math.pi*u2)
    end
    return g
end
