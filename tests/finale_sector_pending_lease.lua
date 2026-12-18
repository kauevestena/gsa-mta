local root=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','finale_sector_geometry',
    'finale_sector_range','finale_sector_slice','finale_sector_field','finale_sector_pending'}) do
    dofile(root..'/core/'..name..'.lua')
end
local J,G,R,B=GSA.codec,GSA.finale_sector_geometry,GSA.finale_sector_range,GSA.finale_sector_pending
local old,port='final_sector_old_center','final_sector_port'
local a,b=G.anchors(old),G.anchors(port)
local state={contract='HIST-11',area='sao_datum_final_corridors',product='pavement_profile',
    mode='van',state='collecting',speed_m_s=-.5,now_s=30,expires_s=30,
    first_slice_corridor=port,pending_lidar_returns=9999}
local cap={protected_returns=0,free_storage=10,autonomy_s=10,crew_fled=false}
local function packet(tick,sector,camera)
    local at=G.anchors(sector).start
    local time=tick/60
    return {tick=tick,time_s=time,profile_id='lidar-l6',rack_calibrated=true,
        finale_ranges=R.observe(sector,at,0,tick),
        mount={lever_arm_body_m={0,0,2.4},sensor_to_body_xyzw={0,math.sqrt(.5),0,math.sqrt(.5)},time_offset_s=0},
        returns=camera and {} or {{azimuth_rad=0,elevation_rad=0,range_m=2,intensity=.25,number=1,total=1,rain=false}},
        pavement_frame=camera and {sample_id='final_camera_'..string.format('%.0f',tick),timestamp_s=time,
            camera_slot_id='van_pavement_down',strip_index=0,chainage_m=0,transverse_offset_m=0,
            estimated_elevation_m=100.06,rut_mm=0,lens_obstruction=0,occluded=false} or nil}
end
local pending=B.new()
local function fail(id,pad,why)
    local before=J.encode(pending:status())
    local l,r=pending:lease_pending(id,state,pad)
    assert(not l and r==why and J.encode(pending:status())==before,tostring(r)..' != '..why)
end
local function edit(source)
    return J.decode(J.encode(source))
end
assert(pending:append(packet(15,old,true),cap)==0)
fail('batch-1',a.upload,'empty')
assert(pending:append(packet(16,old,false),cap)==1)
fail('batch-1',b.upload,'unload_ineligible') -- A spoofed state sector cannot retag.
fail('batch-1',{a.upload[1]+3,a.upload[2],a.upload[3]+4.00001},'unload_ineligible')
state.speed_m_s=-.500001
fail('batch-1',a.upload,'unload_ineligible')
state.speed_m_s=-.5
state.now_s=30.01
fail('batch-1',a.upload,'unload_ineligible')
state.now_s=30
local pad={a.upload[1]+3,a.upload[2],a.upload[3]+4}
local lease=assert(pending:lease_pending('batch-1',state,pad))
assert(lease.current() and lease.id=='batch-1' and lease.sector==old and lease.return_count==1
    and lease.slice_count==2 and lease.storage_units==1)
local camera=lease.read_slice(1)
assert(camera.pavement_frame.sample_id=='final_camera_15')
camera.pavement_frame.sample_id='tampered'
local ok,why=pending:append(packet(17,old,false),cap)
assert(ok==nil and why=='offloading')
assert(lease.cancel_unwritten() and not lease.current() and lease.read_slice(1)==nil)
lease=assert(pending:lease_pending('batch-1',state,pad))
local durable={id='batch-1',sector=old,return_count=1,slice_count=2,storage_units=1,
    sha256=string.rep('a',64),durable=true}
local campaign=edit(durable); campaign.durable=nil; campaign.protected=true
local no_write, no_write_reason=lease.release_verified(durable,campaign)
assert(no_write==nil and no_write_reason=='unsealed_lease' and lease.current())
assert(not lease.seal('bogus') and lease.seal(durable.sha256) and not lease.seal(string.rep('b',64)))
assert(not lease.cancel_unwritten())
local other_durable,other_campaign=edit(durable),edit(campaign)
other_durable.sha256,other_campaign.sha256=string.rep('b',64),string.rep('b',64)
local unmatched,unmatched_reason=lease.release_verified(other_durable,other_campaign)
assert(unmatched==nil and unmatched_reason=='commit_unverified')
lease=assert(pending:lease_pending('batch-1',state,pad))
assert(not lease.seal(other_durable.sha256) and lease.seal(durable.sha256))
for _, edit_key in ipairs({'sha256','sector','id','return_count','slice_count','storage_units','protected'}) do
    local malformed=edit(campaign)
    malformed[edit_key]=({sha256=string.rep('b',64),sector=port,id='batch-2',return_count=2,
        slice_count=1,storage_units=0,protected=false})[edit_key]
    local old_lease=lease
    local released,error_name=old_lease.release_verified(durable,malformed)
    assert(released==nil and error_name=='commit_unverified' and pending:status().return_count==1)
    assert(not old_lease.current() and not old_lease.cancel_unwritten())
    fail('batch-2',a.upload,'resolve_prior_offload')
    lease=assert(pending:lease_pending('batch-1',state,pad))
    assert(not lease.cancel_unwritten() and lease.read_slice(1).pavement_frame.sample_id=='final_camera_15')
    assert(old_lease.release_verified(durable,campaign)==nil and lease.current())
end
assert(lease.pause() and not lease.current())
lease=assert(pending:lease_pending('batch-1',state,pad))
assert(lease.release_verified(durable,campaign)==1 and not lease.current())
assert(pending:status().sector==nil and pending:status().return_count==0 and pending:status().frame_count==0)
assert(pending:append(packet(16,port,false),cap)==nil) -- physical tick identity survives release
assert(pending:append(packet(17,port,false),cap)==1 and pending:status().sector==port)
fail('batch-1',a.upload,'already_released')
print('GSA_MTA_FINALE_PENDING_LEASE_PASS same-pad gating, same-ID retry, dual receipts')
