local root=assert(arg[1])
for _,m in ipairs({'codec','science','calibration','lidar','navigation','tunnel_pose',
    'tunnel_slice','tunnel_capture','tunnel_surfaces','tunnel_returns'}) do dofile(root..'/core/'..m..'.lua') end
local R=GSA.tunnel_returns
local function near(a,b,tol) assert(math.abs(a-b)<tol,string.format('%.15f != %.15f',a,b)) end
-- Derived independently from the original SplitMix64 default seed and
-- upper-52-bit uniform conversion, not from the Lua port.
local expected={0.7517241804215925,0.915687722764105,0.7707765023108969,0.4840241830680402,
    0.44574903451516146,0.5225782843492833,0.9890717712522884,0.28407349147980676}
local rng=R.random()
for _,u in ipairs(expected) do near(rng:uniform(),u,1e-15) end
local src={500700,7401820,102}
local pulse=R.sampler(R.random())
local hit=pulse(src,{0,0,-1},50,.01,false)[1]
near(hit.range_m,2.425+.01*0.05463506682723302,1e-9)
assert(hit.number==1 and hit.total==1 and hit.intensity==.9 and not hit.rain and hit.surface_id==nil)
hit=pulse(src,{0,0,-1},50,.01,false)[1]
near(hit.range_m,2.425-.01*0.4161427427741044,1e-9) -- same Box–Muller spare as original
local function fake(values,normal)
    local i=0
    return {uniform=function() i=i+1; return assert(values[i]) end,normal=function() return normal end}
end
local rain=R.sampler(fake({.019,.5}))(src,{0,0,1},50,.01,true)[1]
assert(rain.rain and rain.intensity==.15 and rain.range_m==19)
assert(#R.sampler(fake({.5}))(src,{0,0,-1},3,.01,true)==0) -- 2.40 m wet range cannot reach deck
assert(#R.sampler(fake({.901}))(src,{0,0,-1},50,.01,false)==0)
local clamped=R.sampler(fake({.1},-1000))(src,{0,0,-1},50,.01,false)[1]
assert(clamped.range_m==.05)
local grazing=R.sampler(fake({.01},0))(src,{1,0,-.08},50,.01,false)[1]
assert(grazing.intensity==.09)
local q=math.sqrt(.5)
local mount={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,q,0,q},time_offset_s=0}
local rack={calibrated=true,physical=mount,estimate=mount}
local capture=GSA.tunnel_capture.record
local a=assert(capture(123,'lidar-bench',{500780,7401820,100},math.pi/2,rack,nil,true,R.sampler()))
local b=assert(capture(123,'lidar-bench',{500780,7401820,100},math.pi/2,rack,nil,false,R.sampler()))
assert(GSA.codec.encode(a)==GSA.codec.encode(b),'roof must route the measured returns through the same dry stream')
assert(#GSA.tunnel_slice.reconstruct(a).samples==#a.returns)
print('PASS HIST-06 measured tunnel pulses: original RNG, opaque detection, noise and rain')
