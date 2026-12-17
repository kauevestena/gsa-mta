local root=assert(arg[1])
for _,n in ipairs({'codec','science','calibration','lidar','tunnel_pose','tunnel_slice','tunnel_capture',
        'tunnel_returns','viaduct_field_range','viaduct_capture','viaduct_surfaces','viaduct_returns',
        'viaduct_pending','viaduct_chunks','viaduct_chunk_decoder','viaduct_read_batch','viaduct_protected_view',
        'viaduct_lidar_slice','viaduct_ordered_points','viaduct_height_form','port_works_review',
        'finale_sector_cloud_grid','viaduct_underside_grid','viaduct_prepared_office','viaduct_recorded_office'}) do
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
local function harness(ids,opts,start)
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
    (start or V.start)(open,assignment,rev,ids,schedule,current,function(ok,result)
        done_calls=done_calls+1
        assert(done_calls==1)
        res={ok,result}
    end)
    local step=0
    while #queue>0 do
        local work=table.remove(queue,1)
        if opts.change_at and step==opts.change_at then stable=false end
        work()
        step=step+1
        assert(step<200)
    end
    assert(done_calls==1)
    return res,opened,step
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

local O=GSA.viaduct_recorded_office
local controls={{id='V01',h_m=101,n_g_m=4},{id='V02',h_m=102,n_g_m=4},{id='V03',h_m=103,n_g_m=4}}
local submitted={}
for _,c in ipairs(controls) do
    submitted[#submitted+1]={id=c.id,bound_control=c.id,reported_h_m=c.h_m,reported_orthometric_m=c.h_m-c.n_g_m}
end
local function start_office(open,a,r,ids,schedule,current,done)
    return O.start_protected(open,a,r,ids,controls,submitted,schedule,current,done)
end
local reviewed,read,spent=harness({'east','west'},nil,start_office)
assert(reviewed[1] and #read==2 and read[1]=='east' and read[2]=='west')
local expected=assert(O.review({contract='HIST-07',machine_protected_batch_ids={'east','west'},artifacts={
    {id='east',contract='HIST-07',stage='protected',lidar_slices=east_slices},
    {id='west',contract='HIST-07',stage='protected',lidar_slices=west_slices},
}},controls,submitted))
assert(J.encode(reviewed[2])==J.encode(expected))
for _,cut in ipairs({0,math.floor(spent/2),spent-1}) do
    local stale=harness({'east','west'},{change_at=cut},start_office)
    assert(stale[1]==false and type(stale[2])=='string')
end
local without=harness({},nil,start_office)
assert(without[1] and not without[2].reviewed and without[2].checks==nil)
local absent=harness({'east','west'},{missing='west'},start_office)
assert(not absent[1] and absent[2]=='incomplete_selection')
print('GSA_MTA_VIADUCT_OFFICE_PROTECTED_READ_PASS')
