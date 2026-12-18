local root, expected = assert(arg[1]), assert(arg[2])
for _, name in ipairs({'codec','science','tunnel_pose','tunnel_slice',
        'finale_sector_geometry','finale_sector_range','finale_sector_slice','finale_sector_office_preparation',
        'finale_sector_strip_support','finale_sector_pavement_fit','finale_sector_pavement_qc',
        'finale_sector_pavement_replay','finale_sector_cloud_unique','finale_sector_cloud_grid',
        'finale_sector_cloud_planes','finale_sector_cloud_replay'}) do
    dofile(root .. '/core/' .. name .. '.lua')
end
local J, F, G = GSA.codec, GSA.finale_sector_slice, GSA.finale_sector_geometry
local file = assert(io.open(expected, 'rb'))
local fixture = J.decode(assert(file:read('*a')))
assert(file:close())
local point = fixture.cases['old-center-half-to-zero']
local id = point.observation.corridor
local function measured(az, el, r, rain)
    return {azimuth_rad=az,elevation_rad=el,range_m=r,intensity=.5,number=1,total=1,rain=rain}
end
local slice = {tick=25,time_s=25/60,profile_id='lidar-l6',rack_calibrated=true,finale_ranges=point.observation,
    mount={lever_arm_body_m={.12,-.10,.25},sensor_to_body_xyzw={0,0,math.sqrt(.5),math.sqrt(.5)},time_offset_s=0},
    returns={measured(0,0,.35,false),measured(.25,0,.33,true),measured(0,math.pi/2,1,false)},
    stored_pose={999,999,999}}
local before = J.encode(slice)
local prepared = F.reconstruct(slice,id)
assert(J.encode(slice) == before)
local a = prepared.samples[1]
local theta = point.solve.heading_rad
local xx, yy = .12, -.10+.35 -- explicit +90 degree yaw of the saved polar ray
local e, n, z = point.solve.position_enu_m[1],point.solve.position_enu_m[2],point.solve.position_enu_m[3]
local want = {e+math.cos(theta)*xx-math.sin(theta)*yy,n+math.sin(theta)*xx+math.cos(theta)*yy,z+.25}
for i=1,3 do assert(math.abs(a.position_enu_m[i]-want[i]) < 2e-7) end
assert(a.sample_id == '25600' and a.physical_timestamp_seconds == 25/60
    and a.return_number == 1 and a.intensity == .5 and not a.synthetic_rain)
assert(prepared.samples[2].sample_id == '25601' and prepared.samples[2].synthetic_rain)
assert(prepared.samples[3].sample_id == '25602')
assert(not pcall(F.reconstruct,slice,'final_sector_port'), 'accepted a different sector tag')
local drive = G.anchors(id).start
local frame_slice = {tick=120,time_s=2,profile_id='lidar-l6',rack_calibrated=true,mount=slice.mount,returns={},
    finale_ranges=GSA.finale_sector_range.observe(id,{drive[1]+4,drive[2],drive[3]},0,120),
    pavement_frame={sample_id='final_camera_120',timestamp_s=2,camera_slot_id='van_pavement_down',
        chainage_m=4.25,strip_index=0,transverse_offset_m=0,estimated_elevation_m=100.06,
        rut_mm=0,lens_obstruction=0,occluded=false}}
assert(F.reconstruct(frame_slice,id).pavement_frame.sample_id == 'final_camera_120')
assert(#F.reconstruct(frame_slice,id).samples == 0)
for _, tag in ipairs({'wrong-cadence','wrong-clock','wrong-role','no-return-or-frame','invalid-portal'}) do
    local bad = J.decode(J.encode(frame_slice))
    if tag == 'wrong-cadence' then bad.tick, bad.time_s = 121,121/60
    elseif tag == 'wrong-clock' then bad.pavement_frame.timestamp_s=1.99
    elseif tag == 'wrong-role' then bad.pavement_frame.camera_slot_id='camera'
    elseif tag == 'no-return-or-frame' then bad.pavement_frame=nil
    else bad.finale_ranges.zupt_portal=0 end
    assert(not pcall(F.reconstruct,bad,id),tag)
end
local protected = {{sector=id,slices={slice,frame_slice,{rack_calibrated=false}}},
    {sector='final_sector_port',slices={{rack_calibrated=true}}}}
local saved = J.encode(protected)
local report = F.review_already_protected(protected,id)
assert(report.uploaded and not report.passes and report.cloud.raw_count == 1 and report.cloud.unique_count == 1)
assert(report.pavement.pavement.covered == 0 and J.encode(protected) == saved)
local invalid = J.decode(saved)
invalid[1].slices[1].mount=nil
assert(not pcall(F.review_already_protected,invalid,id),'malformed protected packet partially approved')
print('GSA_MTA_FINALE_RECORDED_SLICE_PASS range pose, saved mount, and camera-only custody')
