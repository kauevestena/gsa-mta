-- Offline disposable test. Substitute this sentinel with stage, commit or
-- restore, then run three fresh processes against one isolated QA database.
local phase='__PHASE__'
assert(phase=='stage' or phase=='commit' or phase=='restore')
local C,J,Sql=GSA.viaduct_chunks,GSA.codec,GSA.viaduct_chunk_store
local function sha(b) return hash('sha256',b) end
local raw={tick=1,time_s=1/60,profile_id='lidar-bench',rack_calibrated=true,mount={},
    viaduct_ranges={corridor='port_viaduct'},returns={}}
for i=1,40 do raw.returns[i]={range_m=1.01+i/200,azimuth_rad=i/200,elevation_rad=-.15,
    intensity=.862,number=1,total=1,rain=false} end
local id='capacity-witness'
local episode='qa-viaduct-a'
local maker=assert(C.prepare({id=id,return_count=40,slice_count=1,storage_units=1,
    current=function() return true end, read_slice=function() return raw end},episode,sha,1024))
local chunks,receipt={},nil
while not receipt do
    local ev,p=maker.step(32)
    assert(ev~='failed')
    if ev=='chunk' then chunks[p.ordinal]=p end
    if ev=='complete' then receipt=p end
end
assert(#chunks>=3)
Sql.open(function(ok,bind)
    assert(ok)
    local a,b=assert(bind('career-a',episode)),assert(bind('career-b',episode))
    local sibling=assert(bind('career-a','qa-viaduct-b'))
    if phase=='stage' then
        a.stage(id,chunks[1],function(written)
            assert(written)
            a.stage(id,chunks[1],function(same)
                assert(same,'same ordinal and bytes should be idempotent')
                local different=chunks[1].bytes:sub(1,-2)..'!'
                local conflict={ordinal=1,bytes=different,sha256=sha(different)}
                a.stage(id,conflict,function(accepted)
                    assert(not accepted,'same ordinal with different authenticated bytes replaced it')
                    a.commit(receipt,10,function() return true end,function(complete)
                        assert(not complete,'incomplete became visible')
                        a.read(id,function(read,row)
                            assert(read and row==nil)
                            a.read_chunk(receipt,1,function(visible)
                                assert(not visible,'staged bytes visible')
                                print('NATIVE_VIADUCT_CHUNK_STORE_STAGED_HIDDEN')
                            end)
                        end)
                    end)
                end)
            end)
        end)
    elseif phase=='commit' then
        local altered={ordinal=2,bytes=chunks[2].bytes..'!',sha256=chunks[2].sha256}
        a.stage(id,altered,function(accepted)
            assert(not accepted)
            local function more(i)
                if i>#chunks then
                    return a.commit(receipt,20,function() return false end,function(cancelled)
                        assert(not cancelled)
                        a.commit(receipt,23,function() return true end,function(committed,row)
                            assert(committed and row.saved_at==23 and row.sha256==receipt.sha256)
                            a.commit(receipt,45,function() return true end,function(retry,same)
                                assert(retry and same.saved_at==23)
                                print('NATIVE_VIADUCT_CHUNK_STORE_ONE_COMMIT')
                            end)
                        end)
                    end)
                end
                a.stage(id,chunks[i],function(staged) assert(staged);more(i+1) end)
            end
            more(2)
        end)
    else
        a.read(id,function(read,row)
            assert(read and row.saved_at==23 and row.sha256==receipt.sha256)
            b.read(id,function(allowed,missing)
                assert(allowed and missing==nil)
                local data={}
                local function restore(i)
                    if i>#chunks then
                        local decoded=J.decode(table.concat(data))
                        assert(decoded.assignment_id==episode and decoded.contract=='HIST-07'
                            and decoded.lidar_slices[1].returns[40].range_m==raw.returns[40].range_m)
                        sibling.read(id,function(ok,other)
                            assert(ok and other==nil)
                            sibling.read_chunk(row,1,function(leaked)
                                assert(not leaked)
                                print('NATIVE_VIADUCT_CHUNK_STORE_RESTART_EXACT')
                            end)
                        end)
                        return
                    end
                    a.read_chunk(row,i,function(loaded,bytes)
                        assert(loaded and bytes==chunks[i].bytes)
                        data[i]=bytes
                        restore(i+1)
                    end)
                end
                restore(1)
            end)
        end)
    end
end)
