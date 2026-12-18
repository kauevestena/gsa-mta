-- Test-only native replay. No actual players, account markers or settlement.
local Office,J=GSA.viaduct_recorded_office,GSA.codec
local function read(path)
    local file=assert(fileOpen(path,true))
    local data=fileRead(file,fileGetSize(file))
    assert(fileClose(file))
    return J.decode(data)
end
local ranges,height=read('qa-viaduct-ranges.json'),read('qa-viaduct-heights.json')
local forms,all,last_cell,wrong=GSA.viaduct_office_fixture(ranges,height)
local baseline={}
for _,row in ipairs(all) do if row~=wrong then baseline[#baseline+1]=row end end
local Ch,Sql=GSA.viaduct_chunks,GSA.viaduct_chunk_store
local assignment, revision='native-viaduct-smoke','qa-v1'
local function sha(bytes) return hash('sha256',bytes) end
local function distill(id,slices)
    local maker=assert(Ch.prepare({id=id,return_count=#slices,slice_count=#slices,
        storage_units=math.floor((#slices+999)/1000),current=function() return true end,
        read_slice=function(i) return slices[i] end},assignment,sha))
    local chunks,rc={},nil
    while not rc do
        local state,value=maker.step(192)
        assert(state~='failed')
        if state=='chunk' then chunks[#chunks+1]=value end
        if state=='complete' then rc=value end
    end
    assert(#chunks>0)
    return {receipt=rc,chunks=chunks}
end
local function stage(store,batch,at,done)
    if at>#batch.chunks then return done() end
    store.stage(batch.receipt.manifest.id,batch.chunks[at],function(ok)
        assert(ok); stage(store,batch,at+1,done)
    end)
end
local function commit(store,batch,time,done)
    store.commit(batch.receipt,time,function() return true end,function(ok,row)
        assert(ok and row and row.sha256==batch.receipt.sha256); done()
    end)
end
local function inspect(store,protected,mode,done)
    local calls,reads=0,0
    local schedule,close=GSA.viaduct_office_read.native_schedule(function()
        error('native Office scheduler unavailable')
    end)
    Office.start_protected(function(a,id,respond)
        assert(a==assignment)
        store.read(id,function(ok,row)
            assert(ok and row and Ch.check_manifest(row,assignment,sha))
            outputServerLog('Native Office reading '..id..' / '..#row.manifest.chunks..' chunks')
            local i=0
            respond({is_current=function() return true end,read_next=function(f)
                i=i+1
                if not row.manifest.chunks[i] then return f(true,nil) end
                reads=reads+1
                store.read_chunk(row,i,f)
            end})
        end)
    end,assignment,revision,protected,height.published_controls,forms[mode],
        function(next_step) calls=calls+1; schedule(next_step) end,
        function(a,r) return a==assignment and r==revision end,function(ok,report)
            close()
            assert(ok and report and report.reviewed,tostring(report))
            outputServerLog('Native Office case completed: '..calls..' scheduler steps, '..reads..' chunks')
            done(report)
        end)
end
addEventHandler('onResourceStart',resourceRoot,function()
    setTimer(function()
        local found,tunnel,review,stop,walk=false,false,false,false,false
        for _,name in pairs(getCommandHandlers(getThisResource())) do
            if name=='gsaviaductpractice' then found=true end
            if name=='gsatunnelpractice' then tunnel=true end
            if name=='gsatunnelreview' then review=true end
            if name=='gsatunnelstop' then stop=true end
            if name=='gsatunnelwalk' then walk=true end
        end
        assert(found and tunnel and review and stop and walk and #getElementsByType('player')==0)
        outputServerLog('gsaviaductpractice registered on native server')
        outputServerLog('gsatunnelpractice registered on native server')
        outputServerLog('gsatunnelreview registered on native server')
        outputServerLog('gsatunnelstop registered on native server')
        outputServerLog('gsatunnelwalk registered on native server')
        local west,east=distill('west',baseline),distill('east',last_cell)
        Sql.open(function(ok,bind)
            assert(ok)
            local store=assert(bind('offline-career',assignment))
            stage(store,west,1,function()
                commit(store,west,10,function()
                    stage(store,east,1,function()
                        store.read('east',function(read,row)
                            assert(read and row==nil)
                            inspect(store,{'west'},'correct',function(r)
                                assert(r.checks.grid.point_count==1980 and r.checks.heights.height_gate_passed
                                    and not r.checks.cloud_passed and not r.checks.all_checks_pass)
                                outputServerLog('NATIVE_REVIEW_PENDING_1980')
                                commit(store,east,20,function()
                                    inspect(store,{'west','east'},'one-control-swapped',function(s)
                                        assert(s.checks.grid.point_count==2000 and s.checks.cloud_passed
                                            and not s.checks.all_checks_pass)
                                        outputServerLog('NATIVE_REVIEW_PROTECTED_2000')
                                        inspect(store,{'west','east'},'correct',function(good)
                                            assert(good.checks.all_checks_pass
                                                and J.encode(good.checks.grid)==J.encode(s.checks.grid)
                                                and J.encode(good.checks.panels)==J.encode(s.checks.panels))
                                            outputServerLog('NATIVE_REVIEW_SAME_CLOUD_CORRECTED')
                                            shutdown('offline native Office replay complete')
                                        end)
                                    end)
                                end)
                            end)
                        end)
                    end)
                end)
            end)
        end)
    end,700,1)
end)
