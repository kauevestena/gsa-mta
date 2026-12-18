-- Run first as stage, then as resume, in two fresh isolated MTA processes.
local phase='__PHASE__'
assert(phase=='stage' or phase=='resume')
local C,Store=GSA.finale_sector_chunks,GSA.finale_chunk_staging
local B,Geometry,Range=GSA.finale_sector_pending,GSA.finale_sector_geometry,GSA.finale_sector_range
local sector='final_sector_old_center'
local anchors=assert(Geometry.anchors(sector))
local state={contract='HIST-11',area='sao_datum_final_corridors',product='pavement_profile',
    mode='van',state='collecting',speed_m_s=0,now_s=20,expires_s=60}
local cap={protected_returns=0,free_storage=48,autonomy_s=10,crew_fled=false}
local function sha(bytes) return hash('sha256',bytes) end

local function make(assignment,range)
    local buffer=B.new()
    local returns={}
    for i=1,40 do
        returns[i]={range_m=range+i/300,azimuth_rad=.12,elevation_rad=-.4,intensity=.6,number=1,total=1,rain=false}
    end
    local tick=16
    assert(buffer:append({tick=tick,time_s=tick/60,profile_id='lidar-l6',rack_calibrated=true,
        returns=returns,finale_ranges=Range.observe(sector,anchors.start,0,tick),
        mount={lever_arm_body_m={0,0,2.4},sensor_to_body_xyzw={0,math.sqrt(.5),0,math.sqrt(.5)},time_offset_s=0}},
        cap)==1)
    local lease=assert(buffer:lease_pending('package-1',state,anchors.upload))
    local writer=assert(C.prepare(lease,assignment,sha,1024))
    local chunks,receipt={}
    repeat
        local ev,value=writer.step(8)
        assert(ev=='progress' or ev=='chunk' or ev=='complete',ev)
        if ev=='chunk' then chunks[value.ordinal]=value.bytes end
        if ev=='complete' then receipt=value end
    until receipt
    assert(#chunks>=3 and lease.current())
    return chunks,receipt,{assignment_id=assignment,id=lease.id,sector=lease.sector,sha256=receipt.sha256,
        return_count=lease.return_count,slice_count=lease.slice_count,storage_units=lease.storage_units}
end

local chunks,receipt,identity=make('finale-a',2.0)
local changed,other,different=make('finale-a',2.1)
local sibling_chunks,sibling,sibling_id=make('finale-b',2.1)
assert(different.sha256~=identity.sha256 and changed[1]~=chunks[1])
addEventHandler('onResourceStart',resourceRoot,function()
    Store.open(function(ok,begin,db,publish)
        assert(ok)
        if phase=='stage' then
            begin('career-a',receipt,identity,function(bound,session)
                assert(bound)
                session.push(1,chunks[1],function(wrote)
                    assert(wrote)
                    assert(select(2,session.finish())=='incomplete')
                    publish('career-a',receipt,identity,11,function() return true end,function(partial,err)
                        assert(not partial and err=='missing_chunk')
                        outputServerLog('NATIVE_FINALE_STAGE_PARTIAL')
                    end)
                end)
            end)
            return
        end
        begin('career-a',other,different,function(conflict,reason)
            assert(not conflict and reason=='different_package')
            begin('career-b',other,different,function(bound,other_session)
                assert(bound)
                other_session.push(1,changed[1],function(wrote)
                    assert(wrote and select(2,other_session.finish())=='incomplete')
                    begin('career-a',sibling,sibling_id,function(episode_ok,episode_session)
                        assert(episode_ok)
                        episode_session.push(1,sibling_chunks[1],function(saved)
                            assert(saved and select(2,episode_session.finish())=='incomplete')
                            begin('career-a',receipt,identity,function(restored,session)
                                assert(restored)
                                local function append(i)
                                    if i>#chunks then
                                        local stage=assert(session.finish())
                                        assert(stage.staged_chunks==#chunks and stage.sha256==identity.sha256
                                            and stage.durable==nil and stage.protected==nil)
                                        publish('career-a',receipt,identity,16,function() return false end,
                                            function(stale,reason)
                                            assert(not stale and reason=='stale_lease')
                                            -- Damage an isolated fixture row only. The next read
                                            -- must not turn it into a durable package.
                                            assert(dbExec(db,'UPDATE staged_chunks SET payload=? WHERE scope=? AND ordinal=?',
                                                'wrong raw bytes','career-a/finale-a',1))
                                            publish('career-a',receipt,identity,20,function() return true end,
                                                function(corrupt,why)
                                                assert(not corrupt and why=='wrong_chunk')
                                                assert(dbExec(db,'UPDATE staged_chunks SET payload=? WHERE scope=? AND ordinal=?',
                                                    chunks[1],'career-a/finale-a',1))
                                                publish('career-a',receipt,identity,23,function() return true end,function(saved)
                                                    assert(saved and saved.durable and saved.protected==nil
                                                        and saved.stored_at==23 and saved.sha256==identity.sha256
                                                        and saved.return_count==identity.return_count)
                                                    publish('career-a',receipt,identity,99,function() return true end,function(retry)
                                                        assert(retry and retry.durable and retry.stored_at==23
                                                            and retry.sha256==saved.sha256)
                                                        outputServerLog('NATIVE_FINALE_STAGE_RESTART_EXACT')
                                                        outputServerLog('NATIVE_FINALE_PUBLISH_EXACT')
                                                    end)
                                                end)
                                            end)
                                        end)
                                        return
                                    end
                                    session.push(i,chunks[i],function(verified)
                                        assert(verified)
                                        append(i+1)
                                    end)
                                end
                                append(1)
                            end)
                        end)
                    end)
                end)
            end)
        end)
    end)
end)
