addEventHandler('onResourceStart',resourceRoot,function()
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
local buffer=B.new()
assert(buffer:append(packet(15,old,true),cap)==0)
local raw=packet(16,old,false)
for i=2,500 do raw.returns[i]=raw.returns[1] end
assert(buffer:append(raw,cap)==1)
GSA.finale_chunk_staging.open(function(ok,stage,db,publish,read,open_stream)
    assert(ok)
    local account=assert(addAccount('native-career','offline-fixture-passphrase'))
    local current=true
    local on_pad=true
    local protected_calls=0
    local function digest(bytes) return hash('sha256',bytes) end
    local mark=assert(GSA.finale_campaign_receipt.bind('native-career',function(assignment)
        return current and assignment=='native-finale'
    end,read,function(key) return getAccountData(account,key) end,
        function(key,value) return setAccountData(account,key,value) end,digest))
    T.offload(buffer,'transfer-qa-1',state,a.upload,{
        career='native-career',assignment_id='native-finale',calendar_s=29,hash=digest,
        stage=stage,publish=publish,pump=function(fn) assert(setTimer(fn,20,1)) end,
        vehicle_current=function() return current end,site_current=function() return on_pad end,
        mark_campaign=function(durable,done)
            on_pad=false
            protected_calls=protected_calls+1
            assert(durable.durable and buffer:status().return_count==500)
            mark(durable,done)
        end,
    },function(result,why)
        assert(result,why)
        assert(result.assignment_id=='native-finale' and result.sector==old and result.id=='transfer-qa-1'
            and result.stored_at==29 and result.released_storage_units==1 and result.return_count==500)
        assert(protected_calls==1 and buffer:status().return_count==0)
        assert(select(2,buffer:lease_pending('transfer-qa-1',state,a.upload))=='already_released')
        outputServerLog('NATIVE_FINALE_DUAL_RECEIPT_OFFLOAD_PASS')
        local marker,key,marker_bytes=GSA.finale_campaign_receipt.protected_marker(result,digest)
        assert(marker and getAccountData(account,key)==marker_bytes)
        local selected=true
        local function owns() return selected and getAccountData(account,key)==marker_bytes end
        open_stream('another-career',result,owns,function(absent,error_name)
            assert(not absent and error_name=='missing_package')
            open_stream('native-career',result,owns,function(stream,reason)
                assert(stream,reason)
                stream.read_next(function(first,error_name)
                    assert(not first and error_name=='selection_changed')
                    selected=true
                    open_stream('native-career',result,owns,function(fresh,why)
                        assert(fresh,why)
                        local decoder=assert(GSA.finale_office_decoder.new(result,digest))
                        local ordinal,slices,reads=0,0,0
                        local function run_decode()
                            local status,body,spent=decoder.step(4096)
                            assert(not spent or spent<=4096)
                            if status=='input' then
                                fresh.read_next(function(item,err)
                                    assert(item,err)
                                    if item.complete then
                                        assert(decoder.feed())
                                    else
                                        assert(item.ordinal==ordinal+1 and #item.bytes<=32768)
                                        ordinal=item.ordinal
                                        assert(decoder.feed(item.bytes))
                                    end
                                    assert(setTimer(run_decode,10,1))
                                end)
                                if reads==0 then
                                    fresh.read_next(function(extra,busy) assert(not extra and busy=='busy') end)
                                end
                                reads=reads+1
                            elseif status=='slice' then
                                slices=slices+1
                                if slices==1 then
                                    assert(body.pavement_frame.sample_id=='final_camera_15' and #body.returns==0)
                                else
                                    assert(slices==2 and #body.returns==500 and body.tick==16)
                                end
                                assert(setTimer(run_decode,10,1))
                            elseif status=='complete' then
                                assert(body.id==result.id and body.assignment_id==result.assignment_id
                                    and body.slice_count==2 and body.return_count==500 and body.frame_count==1 and slices==2)
                                fresh.read_next(function(extra,closed) assert(not extra and closed=='closed') end)
                                outputServerLog('NATIVE_FINALE_OFFICE_DECODE_PASS')
                                open_stream('native-career',result,owns,function(stream,err)
                                    assert(stream,err)
                                    GSA.finale_office_replay.start(stream,result,digest,
                                        function(run) assert(setTimer(run,10,1)) end,function(batch,why)
                                        assert(batch,why)
                                        assert(batch.id==result.id and batch.sha256==result.sha256 and #batch.slices==2)
                                        assert(batch.slices[1].pavement_frame.sample_id=='final_camera_15'
                                            and #batch.slices[1].samples==0 and #batch.slices[2].samples==500
                                            and batch.slices[2].samples[1].sample_id==tostring(16*1024))
                                        outputServerLog('NATIVE_FINALE_OFFICE_REPLAY_PASS')
                                    end)
                                end)
                            else
                                assert(status=='progress',status)
                                assert(setTimer(run_decode,10,1))
                            end
                        end
                        run_decode()
                    end)
                end)
                selected=false -- Change after SELECT submission, before its callback.
            end)
        end)
    end)
end)
end)
