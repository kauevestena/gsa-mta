local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','facades'}) do dofile(root..'/core/'..p..'.lua') end
local P,F,J=GSA.platform,GSA.facades,GSA.codec
local function near(a,b) assert(math.abs(a-b)<1e-6,tostring(a)..' != '..tostring(b)) end
local pose=P.pose({500000,7400000,100},math.pi/2,P.profiles.car)
near(pose.origin[1],500000.30);near(pose.origin[2],7400000);near(pose.origin[3],101.15);near(pose.heading,0)
local targets={['facade-a']={500000,7400012,102},['facade-b']={500003,7400012,102},['facade-c']={500006,7400012,102}}
local s=F.new()
for i,x in ipairs({500000,500004}) do
    local a=P.pose({x,7400000,100},math.pi/2+(i-1)*0.15,P.profiles.car)
    for _,id in ipairs(F.ids) do
        local pixel=assert(P.project(F.intrinsics,a,targets[id]))
        assert(F.acquire(s,{id=id..i,feature_id=id,pixel=pixel,origin=a.origin,heading=a.heading,tick=i,qualified=true}))
    end
end
s=F.restore(J.encode(s))
local q=F.evaluate(F.process(s),targets);assert(q.status=='approved');near(q.rmse_m,0)
local track={}
local function step(x,t,key) return P.step(track,{position={x,0,0},time_ms=t,key=key or 'a'},2) end
assert(not step(0,100))
assert(not step(1,300))
assert(step(2,500))
assert(not step(2,700))
assert(not step(40,900)) -- teleport
assert(not step(41,1100,'b')) -- platform switch
assert(not step(42,2300,'b')) -- gap
assert(not step(43,2500,'b'))
assert(step(44,2700,'b'))
print('PASS platform mount, changing orientation reconstruction, legacy save compatibility via existing tests, sampled distance trigger and discontinuities')
