GSA={}
for _,m in ipairs({'codec','bus_photo_offload','bus_photo_batch'}) do
    dofile('resources/gsa/core/'..m..'.lua')
end
local J,M=GSA.codec,GSA.bus_photo_batch
local fh=assert(io.open('tests/fixtures/hist-05-original-photo-batch.json','rb'))
local fixture=J.decode(fh:read('*a'));fh:close()
assert(#fixture.cases==4)
local function state(rows)
    local ids={} for _,row in ipairs(rows) do ids[#ids+1]=row.sample_id end
    return {position_enu={0,0,0},anchors={{object_class='wifi_hotspot',object_id='point',position_enu={0,0,4}}},
        active_contract=true,pending_sample_ids=ids,protected_sample_ids={'old'},state_after_clock='Coletando',
        storage_units_used=#rows,remaining_autonomy_s=0,gimbalina_fled=true,gimbalina_has_fled_to_safety=true}
end
for _,case in ipairs(fixture.cases) do
    assert(J.encode(M.metadata(case.input))==J.encode(case.expected),case.case)
    local s=state(case.input.pending_photos)
    local prep=assert(M.prepare(s,case.input))
    local payload=J.decode(prep.bytes)
    assert(J.encode(payload.photos)==J.encode(case.input.pending_photos),case.case)
    assert(#s.pending_sample_ids==#payload.photos and s.storage_units_used==#payload.photos)
    assert(payload.metadata.calendar_receipt_s==nil and prep.calendar_time_s==case.input.calendar_receipt_s)
    local retry=J.decode(J.encode(case.input));retry.calendar_receipt_s=retry.calendar_receipt_s+300
    assert(M.prepare(s,retry).bytes==prep.bytes)
end
local src=fixture.cases[2].input
local s=state(src.pending_photos)
s.pending_sample_ids[1]='wrong'
assert(select(2,M.prepare(s,src))=='pending_mismatch')
s=state(src.pending_photos);s.state_after_clock='Expirado'
assert(select(2,M.prepare(s,src))=='expired')
src.pending_photos[1].camera_packet={thumbnail_rgb_base64='AAEC',privacy_masks={{x=0,y=1}}}
s=state(src.pending_photos)
local parsed=J.decode(assert(M.prepare(s,src)).bytes)
assert(J.encode(parsed.photos[1].camera_packet)==J.encode(src.pending_photos[1].camera_packet))
assert(M.metadata({pending_photos={}})==nil)
print('GSA_MTA_ORIGINAL_BUS_PHOTO_BATCH_PASS 4')
-- Deterministic checksum double, not native SHA-256 evidence.
local function checksum(bytes)
    local n=7
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.format('%064x',n)
end
local rows,manifests={},{}
local fault='stage_fail'
local stages,commits=0,0
local function copy(t) return J.decode(J.encode(t)) end
local store={
    read=function(id)
        if fault=='read_error' then return false end
        local r=rows[id]
        if not r then return true,nil end
        local rr=copy(r)
        if fault=='corrupt_stage' then rr.bytes=rr.bytes..' ' end
        return true,rr
    end,
    stage=function(row)
        assert(not rows[row.id]); stages=stages+1
        if fault~='stage_fail' then rows[row.id]=copy(row) end
        return false -- An acknowledgement is never used as custody authority.
    end,
    commit=function(id,sha,time)
        commits=commits+1
        local r=assert(rows[id])
        assert(r.sha256==sha and r.stage=='offloading')
        if fault=='commit_fail' then return false end
        r.stage,r.saved_at_s='protected',time
        manifests[id]={id=id,contract=r.contract,sha256=sha,committed_at_s=time}
        return false
    end,
    read_manifest=function(id)
        if fault=='missing_manifest' then return true,nil end
        return true,manifests[id]
    end
}
local batch=copy(fixture.cases[2].input)
s=state(batch.pending_photos)
local snapshot=J.encode(s)
local function protect_error(code)
    local receipt,err=M.protect(s,batch,store,checksum)
    assert(receipt==nil and err==code, tostring(err))
    assert(J.encode(s)==snapshot,'failure consumed or changed input')
end
protect_error('stage_failed')
assert(stages==1 and commits==0)
fault='read_error';protect_error('read_failed')
fault='corrupt_stage';protect_error('invalid_staged_batch')
assert(stages==2 and commits==0)
fault='commit_fail';protect_error('commit_unverified')
assert(commits==1)
fault='missing_manifest';protect_error('manifest_unverified')
assert(commits==2)
fault=nil
batch.calendar_receipt_s=batch.calendar_receipt_s+200
local r=assert(M.protect(s,batch,store,checksum))
assert(r.custody_status=='IdempotentNoOp' and r.protected_at_s==batch.calendar_receipt_s-200)
assert(commits==2 and #r.transition.protected_sample_ids==4 and #r.transition.pending_sample_ids==0)
assert(r.transition.storage_units_used==0 and r.transition.remaining_autonomy_s==0 and J.encode(s)==snapshot)
assert(J.encode(J.decode(rows[batch.batch_id].bytes).photos)==J.encode(batch.pending_photos))
batch.pending_photos[1].camera_packet={changed=true}
protect_error('invalid_staged_batch')
local other=copy(fixture.cases[1].input)
local second=state(other.pending_photos)
local old_commit=store.commit
store.commit=function(id,sha,time)
    old_commit(id,sha,time)
    second.pending_sample_ids[1]='reentrant'
    return false
end
assert(select(2,M.protect(second,other,store,checksum))=='pending_changed_during_offload')
assert(second.storage_units_used==1 and #second.protected_sample_ids==1)
print('GSA_MTA_ORIGINAL_BUS_PHOTO_CUSTODY_PASS 7')
