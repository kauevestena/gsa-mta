local root=assert(arg[1])
for _,n in ipairs({'codec','science','calibration','lidar','tunnel_pose','tunnel_slice','tunnel_capture',
        'tunnel_returns','viaduct_field_range','viaduct_capture','viaduct_surfaces','viaduct_returns',
        'viaduct_pending','viaduct_chunks','viaduct_chunk_decoder','viaduct_read_batch'}) do
    dofile(root..'/core/'..n..'.lua')
end
local J,R,B=GSA.codec,GSA.viaduct_read_batch,GSA.viaduct_pending
local assignment,id='active-viaduct','offload-a'
local sample,buf=GSA.viaduct_returns.sampler(),B.new()
for i=1,3 do
    local row=assert(GSA.viaduct_capture.record(115+i,'kombi',{500680,7401200,100},0,0,true,false,sample))
    local pulse=row.returns[1]
    row.returns={}
    for j=1,50 do row.returns[j]=pulse end -- ordered raw volume fixture
    assert(buf:append(row,0,48,10,false))
end
local count=buf:counts()
local original=J.encode(buf:pending_snapshot())
local envelope={assignment_id=assignment,contract='HIST-07',id=id,lidar_slices=J.decode(original),
    return_count=count,schema_version=1,storage_units=math.floor((count+999)/1000)}
local data=J.encode(envelope)
local Decoder=GSA.viaduct_chunk_decoder
local new=Decoder.new
local tick_bytes,tick_steps=0,0
Decoder.new=function(...)
    local instance=new(...)
    if not instance then return nil end
    local step=instance.step
    instance.step=function(limit)
        local status,value,used=step(limit)
        tick_bytes,tick_steps=tick_bytes+(used or 0),tick_steps+1
        assert(tick_bytes<=R.max_tick_bytes and tick_steps<=R.max_tick_steps)
        return status,value,used
    end
    return instance
end
local function scenario(source,opts)
    opts=opts or {}
    local pending,status,results,cb,ticks,offset={},true,{},nil,0,1
    local marked,reads=true,0
    local shelf={}
    function shelf.is_current() return marked end
    function shelf.read_next(callback)
        assert(cb==nil,'concurrent read')
        cb=callback
        reads=reads+1
    end
    local function schedule(fn)
        pending[#pending+1]=fn
        assert(#pending<=1)
    end
    local function valid(a) return status and a==assignment end
    local function open(a,b,answer)
        assert(a==assignment and b==id)
        answer(not opts.missing and shelf or nil)
        answer(shelf) -- duplicate late approval must not resurrect failure
    end
    R.start(open,assignment,id,schedule,valid,function(ok,r)
        results[#results+1]={ok,r}
    end)
    local got_eof=false
    while #pending>0 or cb do
        if #pending>0 then
            local fn=table.remove(pending,1)
            if opts.after_eof and got_eof then marked=false end
            tick_bytes,tick_steps=0,0
            fn()
            ticks=ticks+1
            assert(ticks<=150)
        else
            assert(#results==0,'tentative data leaked before verified EOF')
            local respond=cb
            cb=nil
            local part
            if offset<=#source then
                part=source:sub(offset,offset+3000)
                offset=offset+#part
            else got_eof=true end
            if opts.kill_marker and reads==2 then marked=false end
            if opts.replace and reads==2 then status=false end
            local good=not (opts.unreadable and reads==2)
            respond(good,part)
            respond(good,part)
        end
    end
    assert(#results==1)
    return results[1],ticks,reads,got_eof
end
local good,ticks,reads,ended=scenario(data)
assert(good[1] and good[2].id==id and good[2].return_count==count and ticks>reads and reads>3 and ended)
assert(J.encode(good[2].slices)==original)
for _,case in ipairs({
    {opts={missing=true},reason='no_protected_batch'},
    {opts={replace=true},reason='protection_changed'},
    {opts={kill_marker=true},reason='protection_changed'},
    {opts={after_eof=true},reason='protection_changed'},
    {opts={unreadable=true},reason='chunk_unreadable'},
    {source=data:sub(1,-3),reason='invalid_batch'},
    {source=data..'}',reason='invalid_batch'},
    }) do
    local bad=scenario(case.source or data,case.opts)
    assert(not bad[1] and bad[2]==case.reason)
end
-- Verify an already-replaced assignment does not even attempt a storage read.
R.start(function() error('unexpected storage open') end,assignment,id,function() error('unexpected frame') end,
    function() return false end,function(ok,why) assert(not ok and why=='assignment_changed') end)
print('GSA_MTA_VIADUCT_READ_BATCH_PASS')
