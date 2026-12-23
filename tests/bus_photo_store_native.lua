-- Disposable native MTA server probe. Substitute __PHASE__ with stage,
-- commit or restore, then use fresh processes over an isolated QA database.
-- Never run this against a player's career or the production resource DB.
local phase='__PHASE__'
assert(phase=='stage' or phase=='commit' or phase=='restore')
local Store,J=GSA.bus_photo_store,GSA.codec
local id='photo-batch-qa'
local bytes=J.encode({photos={{sample_id='q1',sensor_id='cam_front',timestamp_s=1.25,
    quality_pass=false,thumbnail_rgb_base64='AAE='}}})
local digest=hash('sha256',bytes)
Store.open(function(ok,bind)
    assert(ok)
    local a,b=assert(bind('qa_photo_a')),assert(bind('qa_photo_b'))
    if phase=='stage' then
        local row={id=id,contract='HIST-05',stage='offloading',bytes=bytes,sha256=digest,saved_at_s=10}
        a.stage(row,function(staged,readback)
            assert(staged and readback.stage=='offloading' and readback.bytes==bytes)
            a.stage(row,function(same)
                assert(same)
                local conflicting=bytes..' '
                a.stage({id=id,contract='HIST-05',stage='offloading',bytes=conflicting,
                    sha256=hash('sha256',conflicting),saved_at_s=11},function(accepted)
                    assert(not accepted)
                    a.read_protected(id,function(read,protected)
                        assert(read and protected==nil)
                        a.read_manifest(id,function(inspected,manifest)
                            assert(inspected and manifest==nil)
                            print('NATIVE_BUS_PHOTO_STORE_STAGED_HIDDEN')
                        end)
                    end)
                end)
            end)
        end)
    elseif phase=='commit' then
        a.read(id,function(read,row)
            assert(read and row.stage=='offloading' and row.bytes==bytes)
            a.commit(id,bytes,digest,20,function()return false end,function(cancelled)
                assert(not cancelled)
                a.commit(id,bytes,digest,23,function()return true end,function(saved,protected)
                    assert(saved and protected.saved_at_s==23 and protected.bytes==bytes)
                    a.commit(id,bytes,digest,45,function()return true end,function(retry,same)
                        assert(retry and same.saved_at_s==23)
                        print('NATIVE_BUS_PHOTO_STORE_ONE_COMMIT')
                    end)
                end)
            end)
        end)
    else
        a.read_protected(id,function(read,row)
            assert(read and row.protected_at_s==23 and row.sha256==digest and row.bytes==bytes)
            a.read_manifest(id,function(inspected,manifest)
                assert(inspected and manifest.committed_at_s==23 and manifest.sha256==digest)
                b.read_protected(id,function(allowed,missing)
                    assert(allowed and missing==nil)
                    assert(J.decode(row.bytes).photos[1].quality_pass==false)
                    print('NATIVE_BUS_PHOTO_STORE_RESTART_EXACT')
                end)
            end)
        end)
    end
end)
