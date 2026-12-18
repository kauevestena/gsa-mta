local root=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','finale_sector_geometry',
        'finale_sector_range','finale_sector_slice','finale_sector_field','finale_sector_camera'}) do
    dofile(root..'/core/'..name..'.lua')
end
local G,R,C = GSA.finale_sector_geometry,GSA.finale_sector_range,GSA.finale_sector_camera
local id='final_sector_old_center'
local start=G.anchors(id).start
local at={start[1]+15,start[2]+.2,100.1}
-- Separate physical probe origin and noisy estimated pose.
local range=R.observe(id,at,.2,120)
local pose=R.solve(range,2).position_enu_m
local state={contract='HIST-11',area='sao_datum_final_corridors',product='pavement_profile',mode='van',
    speed_m_s=-1,now_s=30,expires_s=30,state='collecting',owned=true,disabled=false}
local function near(a,b) assert(math.abs(a-b)<1e-8,('%g != %g'):format(a,b)) end
local probes={}
local function measure(from,to)
    local n=#probes+1
    probes[n]=from
    near(from[1],at[1]); near(from[2],at[2]+({-.52,0,.52})[n]); near(from[3],100.9)
    near(to[1],from[1]); near(to[2],from[2]); near(to[3],98.9)
    return ({100.012,100.003,100.006})[n],id
end
local f=C.observe(state,at,120,range,.25,.8,measure)
assert(#probes==3 and f.sample_id=='final_camera_120' and f.timestamp_s==2
    and f.camera_slot_id=='van_pavement_down' and f.strip_index==0 and not f.occluded)
near(f.chainage_m,pose[1]-start[1]); near(f.transverse_offset_m,pose[2]-start[2])
near(f.estimated_elevation_m,pose[3]+.8-(100.9-100.003)); near(f.rut_mm,6)
near(f.lens_obstruction,.37)
local replay=GSA.finale_sector_slice.reconstruct({tick=120,time_s=2,profile_id='lidar-l6',rack_calibrated=true,
    mount={time_offset_s=0,lever_arm_body_m={0,0,2.4},sensor_to_body_xyzw={0,math.sqrt(.5),0,math.sqrt(.5)}},
    finale_ranges=range,returns={},pavement_frame=f},id)
assert(#replay.samples==0 and replay.pavement_frame==f)
local function never() error('should not query camera rays') end
assert(C.observe(state,at,121,range,0,0,never)==nil)
state.speed_m_s=.999
assert(C.observe(state,at,120,range,0,0,never)==nil)
state.speed_m_s=1
state.first_slice_corridor='final_sector_port'
assert(C.observe(state,at,120,range,0,0,never)==nil)
state.first_slice_corridor=nil
state.now_s=30.01
assert(C.observe(state,at,120,range,0,0,never)==nil)
state.now_s=30
local wrong=R.observe('final_sector_port',at,.2,120)
assert(C.observe(state,at,120,wrong,0,0,never)==nil)
local hit=0
local masked=C.observe(state,at,120,range,.99,1,function(_,to)
    hit=hit+1
    if hit==1 then return to[3]-.01,id end -- beyond the two-metre ray
    if hit==2 then return 100.01,'rooftop' end -- nearer non-road obstruction
    return 100.01,id
end)
assert(hit==3 and masked.occluded and masked.rut_mm==0 and masked.lens_obstruction==1)
near(masked.estimated_elevation_m,pose[3]+.8)
print('GSA_MTA_FINALE_CAMERA_OBSERVATION_PASS measured three-ray footprint and range-pose timestamp')
