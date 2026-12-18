local root=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','finale_sector_geometry',
    'finale_sector_range','finale_sector_slice','finale_sector_field','finale_sector_pending'}) do
    dofile(root..'/core/'..name..'.lua')
end
local J,G,R,B=GSA.codec,GSA.finale_sector_geometry,GSA.finale_sector_range,GSA.finale_sector_pending
local old,port='final_sector_old_center','final_sector_port'
local function packet(tick,n,camera,sector)
    local at=G.anchors(sector).start
    local time=tick/60
    local rows={}
    for i=1,n do rows[i]={azimuth_rad=0,elevation_rad=0,range_m=2,intensity=.25,number=1,total=1,rain=false} end
    local s={tick=tick,time_s=time,profile_id='lidar-l6',rack_calibrated=true,
        finale_ranges=R.observe(sector,{at[1]+1,at[2],at[3]},0,tick),
        mount={lever_arm_body_m={0,0,2.4},sensor_to_body_xyzw={0,math.sqrt(.5),0,math.sqrt(.5)},time_offset_s=0},
        returns=rows}
    if camera then s.pavement_frame={sample_id='final_camera_'..string.format('%.0f',tick),timestamp_s=time,
        camera_slot_id='van_pavement_down',strip_index=0,chainage_m=1,transverse_offset_m=0,
        estimated_elevation_m=100.06,rut_mm=0,lens_obstruction=.21,occluded=false} end
    return s
end
local function expect(buffer,slice,capacity,reason)
    local before=J.encode(buffer:status())
    local ok,why=buffer:append(slice,capacity)
    assert(ok==nil and why==reason and J.encode(buffer:status())==before,tostring(why)..' != '..reason)
end
local b=B.new()
local cap={protected_returns=0,free_storage=0,autonomy_s=1,crew_fled=false}
local p=packet(15,0,true,old)
assert(b:append(p,cap)==0)
p.finale_ranges.corridor=port; p.pavement_frame.lens_obstruction=0
local status=b:status()
assert(status.sector==old and status.frame_count==1 and status.slice_count==1
    and status.return_count==0 and not status.has_offload_evidence)
local snapshot=b:read_slice(1); snapshot.mount.lever_arm_body_m[3]=0
assert(b:read_slice(1).pavement_frame.lens_obstruction==.21 and b:read_slice(1).mount.lever_arm_body_m[3]==2.4)
expect(b,packet(16,1,false,port),cap,'different_sector')
expect(b,packet(16,1,false,old),cap,'capacity')
cap.free_storage=1
local misaligned=packet(16,1,false,old); misaligned.rack_calibrated=false
assert(b:append(misaligned,cap)==1 and not b:read_slice(2).rack_calibrated)
assert(b:status().has_offload_evidence)
cap.free_storage=0
assert(b:append(packet(17,999,false,old),cap)==0)
assert(b:status().return_count==1000 and b:status().storage_units==1)
expect(b,packet(18,1,false,old),cap,'capacity')
cap.free_storage=1; cap.protected_returns=159000
expect(b,packet(18,1,false,old),cap,'capacity')
cap.protected_returns=158999
assert(b:append(packet(18,1,false,old),cap)==1)
expect(b,packet(18,1,false,old),cap,'out_of_order')
cap.autonomy_s=0
expect(b,packet(30,0,true,old),cap,'capacity')
cap.autonomy_s=1; cap.crew_fled=true
expect(b,packet(30,0,true,old),cap,'capacity')
cap.crew_fled=false
local malformed=packet(30,0,true,old); malformed.pavement_frame.timestamp_s=0
expect(b,malformed,cap,'invalid_slice')
local full=B.new(); cap.protected_returns=0; cap.free_storage=50
for tick=1,48 do assert(full:append(packet(tick,1000,false,old),cap)==1) end
expect(full,packet(49,1,false,old),cap,'capacity')
assert(full:append(packet(60,0,true,old),cap)==0,'exact return cap must not reject a camera-only slice')
assert(full:status().return_count==48000)
-- Even camera-only traffic has the original independent slice cap.
local lenses=B.new(); local template=packet(15,0,true,old)
for i=1,48000 do
    template.tick=i*15; template.time_s=template.tick/60
    template.pavement_frame.timestamp_s=template.time_s
    template.pavement_frame.sample_id='final_camera_'..string.format('%.0f',template.tick)
    assert(lenses:append(template,cap)==0)
end
expect(lenses,packet(48001*15,0,true,old),cap,'capacity')
assert(lenses:status().slice_count==48000 and lenses:status().return_count==0)
print('GSA_MTA_FINALE_PENDING_CAPACITY_PASS sector-bound counts, exact caps and camera-only custody')
