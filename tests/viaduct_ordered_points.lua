local root=assert(arg[1])
for _,n in ipairs({'codec','science','calibration','lidar','tunnel_pose','tunnel_slice','tunnel_capture',
        'tunnel_returns','viaduct_field_range','viaduct_capture','viaduct_surfaces','viaduct_returns',
        'viaduct_lidar_slice','viaduct_ordered_points'}) do dofile(root..'/core/'..n..'.lua') end
local J,R,M=GSA.codec,GSA.viaduct_lidar_slice,GSA.viaduct_ordered_points
local sample=GSA.viaduct_returns.sampler()
local seed=assert(GSA.viaduct_capture.record(116,'kombi',{500680,7401200,100},0,0,true,false,sample))
local function slice(tick,offset,n,calibrated)
    local s=J.decode(J.encode(seed))
    s.tick,s.time_s=tick,tick/60
    s.rack_calibrated=calibrated
    s.returns={}
    for i=1,n do
        local row=J.decode(J.encode(seed.returns[1]))
        row.range_m=row.range_m+offset+i*0.00001
        row.rain=(i%7==0)
        s.returns[i]=row
    end
    return s
end
local batches={
    {id='west',slices={slice(118,.1,1024,true),slice(121,.2,9,false),slice(126,.3,222,true)}},
    {id='east',slices={slice(116,.4,25,true),slice(118,.5,133,true),slice(126,.6,11,true)}},
    {id='later',slices={slice(117,.7,10,false),slice(124,.8,70,true)}}
}
local raw=0
for _,b in ipairs(batches) do for _,s in ipairs(b.slices) do raw=raw+#s.returns end end
local view={assignment_id='viaduct',revision='revision-1',return_count=raw,batches=batches}
local reference=assert(R.replay_already_protected_batches(batches))
local function run(v,limit,end_early)
    local active=true
    local worker=assert(M.new(v,function(a,r)
        return active and a=='viaduct' and r=='revision-1'
    end))
    assert(worker.step(0)=='invalid_budget' and worker.step(129)=='invalid_budget')
    local out,steps={},0
    while true do
        local status,data=worker.step(limit)
        steps=steps+1
        assert(steps<10000)
        if status=='points' then
            assert(#data>=1 and #data<=limit)
            for _,p in ipairs(data) do out[#out+1]=p end
            if end_early then active=false end
        elseif status~='progress' then
            assert(worker.step(limit)=='closed')
            return status,data,out
        end
    end
end
for _,limit in ipairs({1,3,17,128}) do
    local done,result,out=run(view,limit)
    assert(done=='complete' and result.return_count==raw and result.projected_count==#reference.samples
        and J.encode(result.batch_ids)==J.encode(reference.batch_ids)
        and J.encode(out)==J.encode(reference.samples))
    -- At a shared tick, the west batch's first observation precedes the
    -- east batch's same ID; only the established Office filter deduplicates.
    assert(out[26].id==out[1050].id and out[26].up~=out[1050].up)
end
local status,rejected,tentative=run(view,7,true)
assert(status=='stale' and rejected==nil and #tentative>0)
local broken=J.decode(J.encode(view))
broken.return_count=broken.return_count+1
assert(run(broken,128)=='invalid')
broken=J.decode(J.encode(view))
broken.batches[2].slices[2].tick=115
assert(run(broken,17)=='invalid')
broken=J.decode(J.encode(view))
broken.batches[2].id='west'
assert(run(broken,128)=='invalid')
local no,data,points=run({assignment_id='viaduct',revision='revision-1',return_count=0,batches={}},128)
assert(no=='complete' and #points==0 and #data.batch_ids==0)
print('GSA_MTA_VIADUCT_ORDERED_POINTS_PASS')
