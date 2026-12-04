-- Integrated navigation filter: analytical checks and a simulated GNSS outage.
local root=assert(arg[1])
dofile(root..'/core/navigation.lua')
local N=GSA.navigation
local function near(a,b,tol) assert(math.abs(a-b)<=(tol or 1e-9),tostring(a)..' != '..tostring(b)) end

-- Propagation: x=x0+v*dt+a*dt^2/2; P=F P F' + q*[dt^4/4 dt^3/2; dt^3/2 dt^2].
local s=N.new(0,{0,0,0},{1},2)
N.predict(s,1,{1,0,0},0)
near(s.x[1],0.5);near(s.x[4],1);near(s.P[1][1],5);near(s.P[1][4],4);near(s.P[4][4],4)
s=N.new(0,{0,0,0},{1},0)
N.predict(s,2,{0,0,0},1)
near(s.P[1][1],1+4);near(s.P[1][4],4);near(s.P[4][4],4)
assert(not pcall(N.predict,s,1,{0,0,0},1)) -- time cannot run backwards
print('PASS propagation: constant-acceleration state and white-acceleration covariance')

-- Scalar GNSS update: posterior mean and variance of two equal-weight values.
s=N.new(0,{0,0,0},{1},1)
local innovation=N.gnss(s,{2,0,0},1,1)
near(innovation[1],2);near(s.x[1],1);near(s.P[1][1],0.5);near(s.P[3][3],0.5)
-- Joseph form keeps the covariance symmetric.
for i=1,6 do for j=1,6 do near(s.P[i][j],s.P[j][i],1e-12) end end
-- Inverse of a 3 x 3 matrix.
local A={{4,1,0},{1,3,1},{0,1,2}}
local I=N.matrix.mul(A,N.matrix.inverse(A))
for i=1,3 do for j=1,3 do near(I[i][j],i==j and 1 or 0,1e-12) end end
assert(N.matrix.inverse({{1,2},{2,4}})==nil)
print('PASS GNSS update: weighted mean, posterior variance, symmetric Joseph covariance, inverse')

-- ZUPT and DMI with slip-dependent variance.
s=N.new(0,{0,0,0},{1},2);s.x[4]=3
N.zupt(s,0.01)
assert(math.abs(s.x[4])<0.001 and s.P[4][4]<1e-4)
near(N.dmi_sigma(0.05,0),0.05);near(N.dmi_sigma(0.05,1),0.5);near(N.dmi_sigma(0.05,7),0.5)
local grip,slide=N.new(0,{0,0,0},{1},2),N.new(0,{0,0,0},{1},2)
N.dmi(grip,5,{1,0,0},0.05,0);N.dmi(slide,5,{1,0,0},0.05,0.8)
assert(grip.x[4]>slide.x[4] and grip.P[4][4]<slide.P[4][4])
near(grip.x[4],5*4/(4+0.0025),1e-12)
local moving={{speed=0,accel={0,0,0}},{speed=0.01,accel={0.02,0,0}},{speed=2,accel={0,0,0}}}
assert(not N.stationary(moving,3,0.05,0.1))
assert(N.stationary({moving[1],moving[2],{speed=0,accel={0,0.05,0}}},3,0.05,0.1))
assert(not N.stationary({moving[1]},3,0.05,0.1)) -- too few samples
print('PASS ZUPT, DMI slip weighting and explicit stationary eligibility')

-- Deterministic random numbers: reproducible, standard normal moments.
local g1,g2=N.rng(42),N.rng(42)
for _=1,10 do assert(g1.normal()==g2.normal()) end
local g=N.rng(7);local sum,sq,n=0,0,20000
for _=1,n do local v=g.normal();sum=sum+v;sq=sq+v*v end
assert(math.abs(sum/n)<0.03 and math.abs(sq/n-1)<0.05)
print('PASS deterministic generator: reproducible, zero mean, unit variance')

-- Drive east at 5 m/s with a 4 s GNSS outage. The IMU has a constant 2-3 mg bias.
-- Truth is used only to synthesize measurements and to score the estimate.
local function drive(useWheels,seed)
    local rng=N.rng(seed)
    local dt,speed=0.2,5
    local u=N.unit
    local bias={0.02,0.03,0}
    local f=N.new(0,{500000+rng.normal()*0.02,7400000+rng.normal()*0.02,100},{0.02,0.02,0.03},1)
    local worst,sigmaPeak,sigmaEnd=0,0,0
    for step=1,60 do
        local t=step*dt
        local truth={500000+speed*t,7400000,100}
        local accel={bias[1]+rng.normal()*0.05,bias[2]+rng.normal()*0.05,bias[3]+rng.normal()*0.05}
        N.predict(f,t,accel,u.process_accel)
        if useWheels then
            N.dmi(f,speed+rng.normal()*u.dmi_mps,{1,0,0},u.dmi_mps,0)
            N.nhc(f,{0,-1,0},{0,0,1},u.nhc_mps)
        end
        local outage=t>4 and t<=8
        if not outage and step%5==0 then
            N.gnss(f,{truth[1]+rng.normal()*0.02,truth[2]+rng.normal()*0.02,truth[3]+rng.normal()*0.03},0.02,0.03)
        end
        local p=N.position(f)
        local e=math.sqrt((p[1]-truth[1])^2+(p[2]-truth[2])^2+(p[3]-truth[3])^2)
        if outage then worst=math.max(worst,e);sigmaPeak=math.max(sigmaPeak,N.sigma_3d(f)) end
        if t>=4 and t<=4.01 then sigmaEnd=N.sigma_3d(f) end
        if step==60 then
            -- GNSS has resumed: error and uncertainty return to the fix level.
            assert(e<0.06,'recovered error '..e)
            assert(N.sigma_3d(f)<sigmaPeak)
        end
    end
    return worst,sigmaPeak,sigmaEnd
end
local bridged,bridgedSigma,before=drive(true,11)
local inertial,inertialSigma=drive(false,11)
assert(bridged<0.10,'DMI+NHC bridging error '..bridged)
assert(inertial>0.25,'IMU-only drift '..inertial)
assert(bridgedSigma>before and inertialSigma>bridgedSigma)
for seed=1,8 do assert(drive(true,seed)<0.10) end
print(string.format('PASS outage bridging: DMI+NHC worst %.3f m, IMU only %.3f m; uncertainty grows in outage and shrinks on recovery',bridged,inertial))
