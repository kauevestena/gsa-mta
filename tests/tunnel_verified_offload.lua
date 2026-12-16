-- Pure protocol fault injection. In the native probe the real SHA-256 is used;
-- the offline stub only gives different deterministic digests to test bytes.
if arg and arg[1] then
    local root=arg[1]
    for _,m in ipairs({'codec','science','tunnel_pose','tunnel_slice','tunnel_capture','tunnel_buffer',
        'tunnel_custody','tunnel_offload'}) do dofile(root..'/core/'..m..'.lua') end
end
local B,T,C=GSA.tunnel_buffer,GSA.tunnel_offload,GSA.tunnel_capture
local function checksum(bytes)
    if hash then return hash('sha256',bytes) end
    local n=11
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.format('%064x',n)
end
local mount={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,0,0,1},time_offset_s=0}
local rack={calibrated=true,physical=mount,estimate=mount}
local function capture(tick)
    return assert(C.record(tick,'lidar-bench',{500656,7401820,100},0,rack,nil,false,function()
        return {{range_m=5,intensity=.5,number=1,total=1,rain=false}}
    end))
end
local buffer=B.new()
local first=capture(1)
assert(buffer:append(first,0,1)==1)
local total=#first.returns
local id='tunnel-1'
local rows={}
local stages,commits=0,0
local fault='stage_failure'
local miss_readback=false
local store={
    read=function(key)
        if fault=='read_error' or miss_readback then return false end
        local row=rows[key]
        if not row then return true,nil end
        local copy={}
        for k,v in pairs(row) do copy[k]=v end
        if fault=='bad_stage' and copy.stage=='offloading' then copy.bytes=copy.bytes..' ' end
        return true,copy
    end,
    stage=function(row)
        assert(rows[row.id]==nil)
        -- A reentrant backend may not consume or overwrite the leased batch.
        local a,b=buffer:lose_pending()
        assert(a==nil and b=='offloading')
        assert(buffer:append(capture(2),0,4)==nil)
        stages=stages+1
        if fault=='stage_failure' then return false end
        rows[row.id]=row
        return true
    end,
    commit=function(key,digest,stamp)
        commits=commits+1
        local row=assert(rows[key])
        assert(row.sha256==digest and row.stage=='offloading')
        if fault=='stop_before_commit' then return false end
        row.stage,row.saved_at_s='protected',stamp
        if fault=='lost_commit_ack' then miss_readback=true end
        return false -- The command acknowledgement is never authoritative.
    end}
local function send(expected,near,active,now)
    local result,err=T.at_unload(buffer,store,checksum,near,active,id,now or 200)
    assert(err==expected,('wanted %s, got %s'):format(tostring(expected),tostring(err)))
    return result
end
assert(not send('not_at_unload',false,true) and stages==0)
assert(not send('contract_inactive',true,false) and stages==0)
assert(not send('stage_failed',true,true) and stages==1 and buffer:counts()==total)
fault='read_error'
assert(not send('read_failed',true,true) and stages==1 and buffer:counts()==total)
fault='bad_stage'
assert(not send('invalid_staged_batch',true,true) and stages==2 and commits==0 and buffer:counts()==total)
assert(T.read_protected(store,checksum,id)==nil)
fault='stop_before_commit'
assert(not send('commit_unverified',true,true) and commits==1 and buffer:counts()==total)
local restart_store={read=store.read,stage=store.stage,commit=store.commit}
assert(T.read_protected(restart_store,checksum,id)==nil)
fault='lost_commit_ack'
assert(not send('commit_unverified',true,true,220) and commits==2 and buffer:counts()==total)
local append,append_reason=buffer:append(capture(2),0,1)
assert(append==nil and append_reason=='resolve_prior_offload')
local other,other_reason=T.at_unload(buffer,store,checksum,true,true,'wrong-retry',230)
assert(other==nil and other_reason=='resolve_prior_offload' and stages==2)
fault=nil
miss_readback=false
local receipt=send(nil,true,true,230)
assert(receipt.return_count==total and receipt.released_storage_units==1
    and receipt.protected_at_s==220 and commits==2 and buffer:counts()==0)
local staged=T.read_protected(restart_store,checksum,id)
assert(staged and staged.lidar_slices[1].tick==1 and staged.lidar_slices[1].returns[1].range_m==5)
local office=GSA.tunnel_custody.inspect_for_office({artifacts={staged},manifest_batch_ids={id},
    machine_protected_batch_ids={}},true)
assert(office.format_valid==nil,'store cannot mark campaign protection')
assert(buffer:append(capture(2),total,1)==1)
assert(not send('invalid_staged_batch',true,true) and commits==2 and #buffer:pending_snapshot()==1)
assert(buffer:lose_pending()>0 and T.read_protected(restart_store,checksum,id)~=nil)
rows[id].bytes=rows[id].bytes..' '
assert(T.read_protected(restart_store,checksum,id)==nil,'corrupted committed payload must not reach Office')
print('PASS HIST-06 verified offload: checksum, retry, protected readback, vehicle loss and unchanged Office guard')
