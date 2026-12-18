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
local lease=assert(buffer:lease_pending('transfer-qa-1',state,a.upload))
GSA.finale_chunk_staging.open(function(ok,stage,_,publish,read)
    assert(ok)
    T.store(lease,'native-career','native-finale',29,function(bytes) return hash('sha256',bytes) end,
        stage,publish,function(fn) assert(setTimer(fn,20,1)) end,function() return true end,
        function(receipt,why)
            assert(receipt,why)
            assert(receipt.assignment_id=='native-finale' and receipt.sector==old
                and receipt.durable and not receipt.protected and receipt.stored_at==29)
            assert(receipt.return_count==500 and buffer:status().return_count==500 and lease.current())
            local function copy()
                return J.decode(J.encode(receipt))
            end
            local function current() return true end
            local mutable=copy()
            read('native-career',mutable,current,function(checked)
                assert(checked and checked.durable and checked.protected==nil
                    and checked.id==receipt.id and checked.sha256==receipt.sha256
                    and checked.stored_at==29 and checked.slice_count==2)
                read('other-career',copy(),current,function(foreign,why_missing)
                    assert(not foreign and why_missing=='missing_package')
                    local different=copy(); different.sha256=string.rep('0',64)
                    read('native-career',different,current,function(wrong,why_wrong)
                        assert(not wrong and why_wrong=='publication_unverified')
                        local alive=true
                        read('native-career',copy(),function() return alive end,function(stale,why_stale)
                            assert(not stale and why_stale=='stale_lease')
                            assert(select(2,lease.release_verified(checked,nil))=='commit_unverified')
                            outputServerLog('NATIVE_FINALE_TRANSFER_DURABLE_NO_RELEASE')
                            outputServerLog('NATIVE_FINALE_DURABLE_READ_SCOPED')
                        end)
                        alive=false
                    end)
                end)
            end)
            mutable.id='not-original-batch'
            mutable.assignment_id='other-episode'
            mutable.return_count=999
        end)
end)

end)
