local root=assert(arg[1])
for _,n in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
 'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
 'rain_capture','rain_pending_buffer','rain_chunks','rain_chunk_decoder','rain_read_batch'}) do
 dofile(root..'/core/'..n..'.lua')
end
local J,R,B,C=GSA.codec,GSA.rain_read_batch,GSA.rain_pending_buffer,GSA.rain_chunks
local assignment,id='active-rain','offload-a'
local buf=B.new()
local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
 rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m={501390.3,7400836.9,99.95},
 rack_needs_calibration=false}
local resources={protected_returns=0,free_units=3,remaining_autonomy_s=10,gimbalina_fled=false}
local function sample()return {{range_m=5.5,intensity=.5,number=1,total=1,rain=false}}end
for i=1,3 do
 field.rack_needs_calibration=i==2
 assert(buf:capture(115+i,field,.2,0,resources,sample)~=nil)
end
local count=buf.counts()
local original=J.encode(buf.snapshot())
local function hashes(_) return string.rep('a',64) end
local writer=assert(C.prepare(assert(buf:lease_pending(id)),assignment,hashes,1024))
local parts={}
while true do
 local event,item=writer.step(128)
 if event=='chunk' then parts[#parts+1]=item.bytes
 elseif event~='progress' then assert(event=='complete');break end
end
local data=table.concat(parts)
local Decoder=GSA.rain_chunk_decoder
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
assert(good[1] and good[2].id==id and good[2].assignment_id==assignment and good[2].contract=='HIST-08' and good[2].return_count==count and ticks>reads and reads>3 and ended)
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
print('GSA_MTA_RAIN_READ_BATCH_PASS')
