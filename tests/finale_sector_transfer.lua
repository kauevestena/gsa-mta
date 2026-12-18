local root=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','finale_sector_geometry',
    'finale_sector_range','finale_sector_slice','finale_sector_field','finale_sector_pending','finale_sector_chunks','finale_sector_transfer'}) do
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
local C,T=GSA.finale_sector_chunks,GSA.finale_sector_transfer
local function hash_bytes(bytes)
    if hash then return hash('sha256',bytes):lower() end
    local n=0
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end

local function run(mode)
    local buffer=B.new()
    assert(buffer:append(packet(15,old,true),cap)==0)
    local shot=packet(16,old,false)
    for i=2,500 do shot.returns[i]=shot.returns[1] end
    assert(buffer:append(shot,cap)==1)
    local lease=assert(buffer:lease_pending('offload-1',state,a.upload))
    local queue,peak={},0
    local active=true
    local writes,publishes,outcomes=0,0,0
    local function pump(fn)
        queue[#queue+1]=fn
        peak=math.max(peak,#queue)
    end
    local function site() return active end
    local final,why
    T.store(lease,'career','episode',20,hash_bytes,function(career,receipt,identity,done)
        assert(career=='career' and identity.assignment_id=='episode'
            and receipt.sha256==identity.sha256 and #receipt.manifest.chunks>=2)
        -- The first pass has sealed, but did not write anything.
        assert(lease.current() and not lease.cancel_unwritten() and writes==0 and publishes==0)
        local verified=assert(C.verifier(receipt,identity,hash_bytes))
        pump(function()
            done(true,{
                push=function(i,bytes,reply)
                    assert(i==writes+1 and verified.push(i,bytes))
                    writes=writes+1
                    pump(function()
                        if mode=='interrupt' then active=false end
                        reply(true)
                        reply(true) -- duplicate callbacks cannot enqueue extra work
                    end)
                end,
                finish=function()
                    local m=assert(verified.finish())
                    m.staged_chunks=writes
                    return m
                end,
            })
        end)
    end,function(career,receipt,identity,when,current,done)
        assert(career=='career' and when==20 and current() and writes==#receipt.manifest.chunks)
        publishes=publishes+1
        local copy=J.decode(J.encode(identity))
        copy.durable=true
        copy.stored_at=20
        if mode=='wrong_receipt' then copy.storage_units=0 end
        pump(function()
            done(copy)
            done(copy)
        end)
    end,pump,site,function(result,error_name)
        outcomes=outcomes+1
        final,why=result,error_name
    end)
    assert(writes==0 and publishes==0 and outcomes==0)
    for i=1,1000 do
        if #queue==0 then break end
        table.remove(queue,1)()
    end
    assert(peak==1 and #queue==0 and outcomes==1)
    assert(buffer:status().return_count==500 and buffer:status().frame_count==1)
    if mode=='ok' then
        assert(final and final.durable and not final.protected and publishes==1 and lease.current())
        assert(select(2,lease.release_verified(final,nil))=='commit_unverified')
    else
        assert(not final and not lease.current())
        assert((mode=='interrupt' and why=='interrupted' and writes==1 and publishes==0)
            or (mode=='wrong_receipt' and why=='storage_unverified' and publishes==1))
    end
    assert(select(2,buffer:lease_pending('other-id',state,a.upload))=='resolve_prior_offload')
    assert(buffer:lease_pending('offload-1',state,a.upload))
end
run('ok')
run('interrupt')
run('wrong_receipt')
print('GSA_MTA_FINALE_DURABLE_TRANSFER_PASS sealed before stage, current receipt, no release')

local function run_offload(mode)
    local buffer=B.new()
    assert(buffer:append(packet(15,old,true),cap)==0)
    assert(buffer:append(packet(16,old,false),cap)==1)
    local queue,peak={},0
    local car,on_pad=true,true
    local sent,confirmed,calls=0,0,0
    local result,reason
    local function pump(fn) queue[#queue+1]=fn; peak=math.max(peak,#queue) end
    T.offload(buffer,'dual-lease',state,mode=='wrong_pad' and b.upload or a.upload,{
        career='career',assignment_id='episode',calendar_s=24,hash=hash_bytes,pump=pump,
        site_current=function() return on_pad end,
        vehicle_current=function() return car end,
        stage=function(_,receipt,identity,done)
            local v=assert(C.verifier(receipt,identity,hash_bytes))
            done(true,{
                push=function(i,bytes,reply)
                    assert(v.push(i,bytes)); sent=sent+1; pump(function() reply(true) end)
                end,
                finish=function()
                    local ready=assert(v.finish()); ready.staged_chunks=sent; return ready
                end,
            })
        end,
        publish=function(_,receipt,identity,stamp,valid,done)
            assert(sent==#receipt.manifest.chunks and valid())
            identity=J.decode(J.encode(identity))
            identity.durable,identity.stored_at=true,stamp
            pump(function() done(identity) end)
        end,
        mark_campaign=function(durable,done)
            assert(durable.durable and buffer:status().return_count==1 and buffer:status().frame_count==1)
            confirmed=confirmed+1
            on_pad=false -- after storage, leaving the pad alone is not loss of the vehicle
            pump(function()
                local marker=J.decode(J.encode(durable))
                marker.durable,marker.protected=nil,true
                if mode=='bad_campaign' then marker.sector=port end
                if mode=='late_vehicle' then car=false end
                if mode=='same_receipt' then marker.durable=true end
                done(marker)
                done(marker)
            end)
        end,
    },function(value,err)
        result,reason=value,err
        calls=calls+1
    end)
    while #queue>0 do assert(peak==1); table.remove(queue,1)() end
    assert(calls==1)
    if mode=='wrong_pad' then
        assert(result==nil and reason=='unload_ineligible' and sent==0 and confirmed==0)
        assert(buffer:status().return_count==1)
        return
    end
    assert(confirmed==1)
    if mode=='ok' then
        assert(result and result.id=='dual-lease' and result.released_storage_units==1 and result.stored_at==24)
        assert(buffer:status().return_count==0 and buffer:status().frame_count==0)
        assert(select(2,buffer:lease_pending('dual-lease',state,a.upload))=='already_released')
    else
        assert(not result and buffer:status().return_count==1 and buffer:status().frame_count==1)
        assert(reason==(mode=='late_vehicle' and 'interrupted'
            or (mode=='same_receipt' and 'campaign_unverified' or 'commit_unverified')),reason)
        assert(select(2,buffer:lease_pending('other',state,a.upload))=='resolve_prior_offload')
        assert(buffer:lease_pending('dual-lease',state,a.upload))
    end
end
for _,mode in ipairs({'ok','wrong_pad','bad_campaign','late_vehicle','same_receipt'}) do run_offload(mode) end
print('GSA_MTA_FINALE_DUAL_OFFLOAD_PASS matching pad, independent receipts, one release')
