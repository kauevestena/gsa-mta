local root=assert(arg[1])
for _,m in ipairs({'codec','science','calibration','lidar','navigation','tunnel_pose','tunnel_slice',
    'tunnel_capture','tunnel_surfaces','tunnel_returns','port_works_geometry','port_works_range',
    'port_works_slice','port_works_surfaces','port_works_capture','port_works_returns'}) do
    dofile(root..'/core/'..m..'.lua')
end
local R,C,S=GSA.port_works_returns,GSA.port_works_capture,GSA.port_works_slice
local src,down={500270,7401360,102},{0,0,-1}
local function near(a,b) assert(math.abs(a-b)<1e-9,string.format('%.13f != %.13f',a,b)) end
local function fake(values,normal)
    local i=0
    return {uniform=function() i=i+1; return assert(values[i],'unexpected uniform draw') end,
        normal=function() return assert(normal,'unexpected normal draw') end}
end

local pulse=R.sampler()
local hit=pulse(src,down,50,6,.02,false)[1]
near(hit.range_m,2.385+.02*0.05463506682723302)
assert(hit.number==1 and hit.total==1 and hit.intensity==.90 and not hit.rain and hit.surface_id==nil)
hit=pulse(src,down,50,6,.02,false)[1]
near(hit.range_m,2.385-.02*0.4161427427741044)

-- Dry geometry uses the six-metre cap; detector noise may move an
-- otherwise valid geometric hit past six metres before capture filters it.
local cap_src={500245,7401365,105.575}
assert(#R.sampler(fake({}))(cap_src,down,50,5.999,.02,false)==0)
local over=R.sampler(fake({.1},1))(cap_src,down,50,6,.02,false)[1]
near(over.range_m,6.02)
local rain=R.sampler(fake({.019,.5}))(src,down,50,6,.02,true)[1]
near(rain.range_m,19)
assert(rain.rain and rain.intensity==.15)

-- These forced isolated pulses show the separate post-noise and rain policy
-- in an actual L4 record without needing hundreds of random repetitions.
local q=math.sqrt(.5)
local m={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,q,0,q},time_offset_s=0}
local rack={calibrated=true,estimate=m,physical=m}
local at={500270,7401360,100}
local far_rain=function(src2,dir,n,limit,sigma,rain2)
    return R.sampler(fake({.019,.5}))(src2,dir,n,limit,sigma,rain2)
end
assert(C.record(123,at,0,rack,true,far_rain)==nil)
local near_rain=function(src2,dir,n,limit,sigma,rain2)
    return R.sampler(fake({.019,.1}))(src2,dir,n,limit,sigma,rain2)
end
local wet=assert(C.record(123,at,0,rack,true,near_rain))
for _,return_value in ipairs(wet.returns) do assert(return_value.rain);near(return_value.range_m,3.8) end
local dry=assert(C.record(123,at,0,rack,false,R.sampler()))
assert(GSA.codec.encode(dry)==GSA.codec.encode(C.record(123,at,0,rack,false,R.sampler())))
assert(#S.reconstruct(dry).samples==#dry.returns)
print('GSA_MTA_PORT_WORKS_PULSES_PASS original opaque noise and distinct rain/capture limits')
