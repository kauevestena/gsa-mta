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
            local account=assert(addAccount('native-career','offline-fixture-passphrase'))
            local current=true
            local mark=assert(GSA.finale_campaign_receipt.bind('native-career',function(assignment)
                return current and assignment=='native-finale'
            end,read,function(key) return getAccountData(account,key) end,
                function(key,value) return setAccountData(account,key,value) end,
                function(bytes) return hash('sha256',bytes) end))
            mark(receipt,function(campaign,reason)
                assert(campaign,reason)
                assert(campaign.protected==true and campaign.durable==nil and campaign.sha256==receipt.sha256)
                mark(receipt,function(repeated,why)
                    assert(repeated,why)
                    assert(J.encode(repeated)==J.encode(campaign))
                    -- The fixture, not production campaign code, checks the
                    -- original gate can now accept two independent receipts.
                    assert(lease.release_verified(receipt,campaign)==1)
                    assert(buffer:status().return_count==0 and not lease.current())
                    current=false
                    mark(receipt,function(stale,err)
                        assert(stale==nil and err=='stale_assignment')
                        outputServerLog('NATIVE_FINALE_ACCOUNT_RECEIPT_RELEASE_FIXTURE')
                    end)
                end)
            end)
        end)
end)

end)
