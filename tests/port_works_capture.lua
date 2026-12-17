local root=assert(arg[1])
for _,m in ipairs({'codec','science','calibration','lidar','navigation','tunnel_pose','tunnel_slice',
    'tunnel_capture','port_works_geometry','port_works_range','port_works_slice','port_works_surfaces',
    'port_works_capture'}) do dofile(root..'/core/'..m..'.lua') end
local C,W,P,S=GSA.port_works_capture,GSA.port_works_surfaces,GSA.port_works_slice,GSA.tunnel_capture
local q=math.sqrt(.5)
local pose={500270,7401360,100}
local physical={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,q,0,q},time_offset_s=0}
local estimate={lever_arm_body_m={0,0,2.4},sensor_to_body_xyzw={0,q,0,q},time_offset_s=0}
local rack={calibrated=true,physical=physical,estimate=estimate}
local seen,panels=0,0
local function sample(origin,dir,nominal,limit,sigma,rain,channel,index,time)
    assert(origin[1]==pose[1] and origin[2]==pose[2] and origin[3]==102)
    assert(nominal==50 and limit==6 and sigma==.02 and not rain and channel==0 and time==123/60)
    seen=seen+1
    assert(index==S.sweep('lidar-bench',123)[seen].azimuth_index)
    local hit=W.cast(origin,dir,limit)
    if not hit then return {} end
    if hit.surface_id=='WorksPanel_south' then panels=panels+1 end
    return {{range_m=hit.distance_m,intensity=.6,number=1,total=1,rain=false,hit=hit}}
end
local slice=assert(C.record(123,pose,0,rack,false,sample))
assert(seen==#S.sweep('lidar-bench',123) and panels>0)
assert(slice.profile_id=='lidar-bench' and slice.tunnel_ranges==nil and slice.position==nil
    and slice.mount.lever_arm_body_m[3]==2.4 and slice.returns[1].hit==nil)
estimate.lever_arm_body_m[3]=4.0
assert(slice.mount.lever_arm_body_m[3]==2.4,'capture mount must not follow the later rack')
local replay=P.reconstruct(slice)
local panel_up=99.575+.04+.4
local recorded_plate=0
for _,point in ipairs(replay.samples) do
    if math.abs(point.up-panel_up)<.012 then recorded_plate=recorded_plate+1 end
end
assert(recorded_plate==panels)
local function only_edges(_,_,nominal,limit,_,rain)
    assert(nominal==50 and limit==6 and rain)
    return {{range_m=6.00001,intensity=.1,number=1,total=2,rain=true},
        {range_m=6,intensity=.2,number=2,total=2,rain=false}}
end
local wet=assert(C.record(123,pose,0,rack,true,only_edges))
assert(#wet.returns==seen)
for _,r in ipairs(wet.returns) do assert(r.range_m==6 and r.number==2 and r.total==2 and not r.rain) end
local blank=function() return {} end
assert(C.record(123,pose,0,rack,false,blank)==nil)
assert(C.record(123,{500270,7401364,100},0,rack,false,function() error('outside lane') end)==nil)
rack.calibrated=false
local invalid=assert(C.record(123,pose,0,rack,true,only_edges))
assert(not pcall(P.reconstruct,invalid))
print('GSA_MTA_PORT_WORKS_CAPTURE_PASS L4 slice, exact cutoff, measured-only replay')
