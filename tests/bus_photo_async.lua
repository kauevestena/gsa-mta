GSA={}
for _,m in ipairs({'codec','bus_photo_offload','bus_photo_batch','bus_photo_async'}) do
    dofile('resources/gsa/core/'..m..'.lua')
end
local J,M=GSA.codec,GSA.bus_photo_async
local function hash(bytes)
    local n=31
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.format('%064x',n)
end
local function copy(v)return J.decode(J.encode(v)) end
local callbacks,rows,manifest={},{},{}
local fault='stage_missing'
local lease=true
local commits=0
local store={
    read=function(id,cb)
        callbacks[#callbacks+1]=function()
            if fault=='read_error' then return cb(false) end
            cb(true,rows[id] and copy(rows[id]))
        end
    end,
    stage=function(row,cb)
        callbacks[#callbacks+1]=function()
            if fault~='stage_missing' then rows[row.id]=copy(row) end
            cb(false) -- write ack is untrusted
            cb(false) -- duplicate callback should have no effect
        end
    end,
    commit=function(id,bytes,digest,time,still_valid,cb)
        callbacks[#callbacks+1]=function()
            if not still_valid() or fault=='commit_missing' then return cb(false) end
            commits=commits+1
            local row=assert(rows[id]);assert(row.stage=='offloading' and row.bytes==bytes and row.sha256==digest)
            row.stage,row.saved_at_s='protected',time
            manifest[id]={id=id,contract=row.contract,sha256=digest,committed_at_s=time}
            if fault=='lost_lease' then lease=false end
            cb(false) -- lost command ack
        end
    end,
    read_manifest=function(id,cb)
        callbacks[#callbacks+1]=function()
            cb(true,fault~='manifest_missing' and manifest[id] or nil)
        end
    end,
    read_protected=function(id,cb)
        callbacks[#callbacks+1]=function()
            local row=rows[id]
            if not row or row.stage~='protected' then return cb(true,nil) end
            cb(true,{id=id,contract=row.contract,bytes=fault=='corrupt' and row.bytes..' ' or row.bytes,
                sha256=row.sha256,protected_at_s=row.saved_at_s})
        end
    end
}
local function make(id)
    local source={batch_id=id,contract_id='HIST-05',calendar_receipt_s=200,
        pending_photos={{sample_id='photo1',sensor_id='cam_front',timestamp_s=2,quality_pass=false,packet='raw'}}}
    local state={position_enu={0,0,0},anchors={{object_class='office_entry',object_id='office',position_enu={1,1,2}}},
        active_contract=true,pending_sample_ids={'photo1'},protected_sample_ids={},state_after_clock='Coletando',
        storage_units_used=1,remaining_autonomy_s=0,gimbalina_fled=true,gimbalina_has_fled_to_safety=true}
    return state,source
end
local function run(state,source,expected,mutate)
    local snap=J.encode(state)
    local count,receipt,reason=0,nil,nil
    M.protect(state,source,store,hash,function() return lease end,function(r,why)
        count=count+1;receipt=r;reason=why
    end)
    if #callbacks>0 then assert(count==0,'accepted before callback') end
    if mutate then mutate() end
    while #callbacks>0 do local cb=table.remove(callbacks,1);cb() end
    assert(count==1 and reason==expected,tostring(reason))
    if not mutate then assert(J.encode(state)==snap) end
    return receipt
end
local state,source=make('batch')
assert(not run(state,source,'stage_failed'))
fault='read_error';assert(not run(state,source,'read_failed'))
fault='commit_missing';assert(not run(state,source,'commit_unverified'))
fault='manifest_missing';assert(not run(state,source,'manifest_unverified'))
fault='corrupt';assert(not run(state,source,'protected_readback_failed'))
fault=nil
source.calendar_receipt_s=300
local retry=assert(run(state,source,nil))
assert(retry.custody_status=='IdempotentNoOp' and retry.protected_at_s==200 and commits==1)
assert(retry.transition.storage_units_used==0 and retry.transition.remaining_autonomy_s==0)
assert(retry.transition.protected_sample_ids[1]=='photo1' and #retry.transition.pending_sample_ids==0)
local other,other_source=make('other')
local done=assert(run(other,other_source,nil))
assert(done.custody_status=='Executed' and commits==2)
local stopped,stopped_source=make('stopped')
fault='lost_lease';assert(not run(stopped,stopped_source,'lease_lost'))
lease=true;fault=nil
local pending,pending_source=make('changed')
assert(not run(pending,pending_source,'lease_lost',function()pending.pending_sample_ids[1]='changed' end))
assert(pending.storage_units_used==1 and #pending.protected_sample_ids==0)
print('GSA_MTA_BUS_PHOTO_ASYNC_PASS 9')
