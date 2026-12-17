local root=assert(arg[1])
for _,n in ipairs({'codec','science','calibration','lidar','tunnel_pose','tunnel_slice','tunnel_capture',
        'tunnel_returns','viaduct_field_range','viaduct_capture','viaduct_surfaces','viaduct_returns',
        'viaduct_pending','viaduct_chunks','viaduct_chunk_decoder','viaduct_read_batch','viaduct_protected_view'}) do
    dofile(root..'/core/'..n..'.lua')
end
local J,B,V=GSA.codec,GSA.viaduct_pending,GSA.viaduct_protected_view
local assignment,rev='viaduct-active','protected-r01'
local sampler=GSA.viaduct_returns.sampler()
local function batch(id,tick,x)
    local s=assert(GSA.viaduct_capture.record(tick,'kombi',{x,7401200,100},0,0,true,false,sampler))
    local b=B.new()
    assert(b:append(s,0,48,10,false))
    local slices=b:pending_snapshot()
    return J.encode({assignment_id=assignment,contract='HIST-07',id=id,lidar_slices=slices,
        return_count=#s.returns,storage_units=math.floor((#s.returns+999)/1000),schema_version=1}),slices
end
local west,west_slices=batch('west',116,500670)
local east,east_slices=batch('east',118,500690)
local hidden=batch('unlisted',117,500680)
local fragments={west=west,east=east,unlisted=hidden}
local function harness(ids,opts)
    opts=opts or {}
    local queue,opened,res={}, {}, {}
    local stable,done_calls=true,0
    local function schedule(fn) queue[#queue+1]=fn; assert(#queue<=1) end
    local function open(a,id,deliver)
        assert(a==assignment)
        opened[#opened+1]=id
        if id==opts.missing or not fragments[id] then return deliver(nil) end
        if #opened==2 and opts.change_on_second then stable=false end
        local bytes=fragments[id]
        local at=1
        deliver({is_current=function() return stable end,
            read_next=function(cb)
                local part
                if at<=#bytes then part=bytes:sub(at,at+1023); at=at+#part end
                cb(true,part)
            end})
    end
    local function current(a,r) return stable and a==assignment and r==rev end
    V.start(open,assignment,rev,ids,schedule,current,function(ok,result)
        done_calls=done_calls+1
        res={ok,result}
    end)
    local step=0
    while #queue>0 do
        local work=table.remove(queue,1)
        work()
        step=step+1
        assert(step<200)
    end
    assert(done_calls==1)
    return res,opened
end
local complete,opened=harness({'east','west'})
assert(complete[1] and complete[2].assignment_id==assignment and complete[2].revision==rev)
local results=complete[2].batches
assert(#results==2 and results[1].id=='east' and results[2].id=='west')
assert(J.encode(results[1].slices)==J.encode(east_slices) and J.encode(results[2].slices)==J.encode(west_slices))
assert(complete[2].return_count==#east_slices[1].returns+#west_slices[1].returns and #opened==2)
local empty=harness({})
assert(empty[1] and #empty[2].batches==0 and empty[2].return_count==0)
for _,ids in ipairs({{'west','west'},{'west','bad/id'},{'west',extra='east'},{[1]='west',[3]='east'}}) do
    local bad,access=harness(ids)
    assert(not bad[1] and bad[2]=='invalid_selection' and #access==0)
end
local lost=harness({'west','east'},{change_on_second=true})
assert(not lost[1] and lost[2]=='selection_changed')
local missing=harness({'west','east'},{missing='east'})
assert(not missing[1] and missing[2]=='incomplete_selection')
local start=GSA.viaduct_read_batch.start
-- Inject already-decoded batches solely to test the cross-batch count and
-- ordering boundaries, independently of one batch's tested decoder.
local sizes={a=48000,b=48000,c=48000,d=16000}
GSA.viaduct_read_batch.start=function(_,a,id,_,active,done)
    assert(active(a))
    done(true,{id=id,slices={{}},return_count=assert(sizes[id])})
    done(true,{id=id,slices={{}},return_count=2})
end
local at_cap=harness({'a','b','c','d'})
assert(at_cap[1] and at_cap[2].return_count==160000 and #at_cap[2].batches==4)
sizes.d=16001
local too_much=harness({'a','b','c','d'})
assert(not too_much[1] and too_much[2]=='selection_too_large')
local many={}
for i=1,130 do many[i]='b'..i; sizes[many[i]]=1 end
local stepped=harness(many)
assert(stepped[1] and #stepped[2].batches==130 and stepped[2].return_count==130)
GSA.viaduct_read_batch.start=start
print('GSA_MTA_VIADUCT_PROTECTED_VIEW_PASS')
