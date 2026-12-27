-- Offline disposable test. Substitute this sentinel with stage, commit or
-- restore, then run three fresh processes against one isolated QA database.
local phase='__PHASE__'
assert(phase=='stage' or phase=='commit' or phase=='restore')
local C,J,Sql=GSA.rain_chunks,GSA.codec,GSA.rain_chunk_store
local function sha(b) return hash('sha256',b) end
local id='capacity-witness'
local episode='qa-rain-a'
local pending=GSA.rain_pending_buffer.new()
local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
 rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m={501390.3,7400836.9,99.95},
 rack_needs_calibration=true}
local resources={protected_returns=0,free_units=3,remaining_autonomy_s=10,gimbalina_fled=false}
local function sample()return {{range_m=5.5,intensity=.5,number=1,total=1,rain=false}}end
assert(pending:capture(1,field,.2,0,resources,sample)~=nil)
local raw=J.encode(pending.snapshot())
local maker=assert(C.prepare(assert(pending:lease_pending(id)),episode,sha,1024))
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
    local sibling=assert(bind('career-a','qa-rain-b'))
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
                                print('NATIVE_RAIN_CHUNK_STORE_STAGED_HIDDEN')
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
                                print('NATIVE_RAIN_CHUNK_STORE_ONE_COMMIT')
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
                        assert(decoded.assignment_id==episode and decoded.contract=='HIST-08'
                            and J.encode(decoded.slices)==raw and decoded.slices[1].rack_needs_calibration==true)
                        sibling.read(id,function(ok,other)
                            assert(ok and other==nil)
                            sibling.read_chunk(row,1,function(leaked)
                                assert(not leaked)
                                print('NATIVE_RAIN_CHUNK_STORE_RESTART_EXACT')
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
