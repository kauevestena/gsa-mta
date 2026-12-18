-- Read one protected batch for the original Office. Up to one 4 KiB
-- decode step or one slice replay runs per scheduled turn. No selection
-- escapes this worker if either verification or the live revision fails.
local Office={}
GSA.finale_office_replay=Office
local Decoder=assert(GSA.finale_office_decoder)
local Slice=assert(GSA.finale_sector_slice)
local Receipt=assert(GSA.finale_campaign_receipt)

function Office.start(stream,expected,digest,schedule,done)
    if type(stream)~='table' or type(stream.read_next)~='function' or type(stream.current)~='function'
            or type(digest)~='function' or type(schedule)~='function' then
        return done(nil,'invalid_office_stream')
    end
    local binding,reason=Receipt.protected_marker(expected,digest)
    if not binding then return done(nil,reason) end
    local decoder=assert(Decoder.new(binding,digest))
    local selected,reader=stream.current,stream.read_next
    local replay,ordinal={},1
    local ended,closed,waiting=false,false,false
    local function finish(value,why)
        if closed then return end
        closed,decoder,replay=true,nil,nil
        return done(value,why)
    end
    local wake
    wake=function()
        schedule(function()
            if closed then return end
            if not selected() then return finish(nil,'selection_changed') end
            local phase,item=decoder.step(Decoder.max_step_bytes)
            if phase=='input' then
                if waiting or ended then return finish(nil,'incomplete_stream') end
                waiting=true
                local request=ordinal
                reader(function(next_chunk,why)
                    if closed or not waiting or request~=ordinal then return end
                    waiting=false
                    ordinal=ordinal+1
                    if not selected() then return finish(nil,'selection_changed') end
                    if type(next_chunk)~='table' then return finish(nil,why or 'incomplete_stream') end
                    if next_chunk.complete==true then
                        if not decoder.feed() then return finish(nil,'invalid_stream_end') end
                        ended=true
                    elseif next_chunk.ordinal~=request or not decoder.feed(next_chunk.bytes) then
                        return finish(nil,'invalid_stream_chunk')
                    end
                    return wake()
                end)
                return
            elseif phase=='slice' then
                if item.rack_calibrated then
                    local ok,data=pcall(Slice.reconstruct,item,binding.sector)
                    if not ok then return finish(nil,'recorded_replay_failed') end
                    replay[#replay+1]=data
                else
                    -- The raw slice was protected, but its calibration was
                    -- rejected. Keep it out of both independent QC inputs.
                    replay[#replay+1]={rack_needs_calibration=true,samples={}}
                end
                return wake()
            elseif phase=='progress' then
                return wake()
            elseif phase=='complete' and ended and #replay==binding.slice_count then
                if not selected() then return finish(nil,'selection_changed') end
                return finish({id=binding.id,sector=binding.sector,sha256=binding.sha256,slices=replay})
            end
            return finish(nil,'recorded_decode_failed')
        end)
    end
    wake()
end

Office.max_plan_step=64
local max_contract_returns=160000

-- Prepare one sector from the host's detached, ordered manifest for the
-- whole active assignment. This is a plan only: neither these identities
-- nor the revision check replace each batch's durable and campaign receipts.
function Office.begin_plan(manifest,assignment,sector,revision,digest,current)
    if type(assignment)~='string' or #assignment<1 or #assignment>96 or not assignment:match('^[%w_-]+$')
            or not GSA.finale_sector_geometry.anchors(sector)
            or type(revision)~='string' or revision==''
            or type(manifest)~='table' or #manifest>max_contract_returns
            or type(digest)~='function' or type(current)~='function' then
        return nil,'invalid_selection'
    end
    if current(assignment,revision)~=true then return nil,'selection_changed' end
    local size=#manifest
    local validated,position,total=0,1,0
    local key,scanning,closed=nil,true,false
    local canonical,seen,selected={},{},{}
    local function finish(status,value)
        closed,manifest,canonical,seen,selected=true,nil,nil,nil,nil
        return status,value
    end
    return {
        step=function(limit)
            if closed then return 'closed' end
            if type(limit)~='number' or limit<1 or limit>Office.max_plan_step or limit%1~=0 then
                return 'invalid_budget'
            end
            if current(assignment,revision)~=true then return finish('selection_changed') end
            for _=1,limit do
                if scanning then
                    local candidate,expected=next(manifest,key)
                    if candidate==nil then
                        if validated~=size then return finish('invalid_manifest') end
                        scanning,manifest,seen=false,nil,nil
                    else
                        if type(candidate)~='number' or candidate<1 or candidate>size or candidate%1~=0 then
                            return finish('invalid_manifest')
                        end
                        local identity=Receipt.protected_marker(expected,digest)
                        if not identity or identity.assignment_id~=assignment or seen[identity.id] then
                            return finish('invalid_manifest')
                        end
                        total=total+identity.return_count
                        if total>max_contract_returns then return finish('selection_too_large') end
                        key,validated=candidate,validated+1
                        seen[identity.id],canonical[candidate]=true,identity
                    end
                else
                    local identity=canonical[position]
                    if identity==nil then
                        if current(assignment,revision)~=true then return finish('selection_changed') end
                        return finish('complete',{scope='manifest_plan_only',assignment_id=assignment,
                            revision=revision,sector=sector,expected=selected,contract_return_count=total})
                    end
                    if identity.sector==sector then selected[#selected+1]=identity end
                    position=position+1
                end
            end
            if current(assignment,revision)~=true then return finish('selection_changed') end
            return 'progress'
        end,
    }
end

-- A host revision covers the exact detached assignment manifest (including
-- completeness and order). open_verified must check the independent
-- campaign receipt and durable stream for this identity; this core has no
-- storage access. The Office receives only a complete selected-sector report.
function Office.review_manifest(manifest,assignment,sector,revision,digest,schedule,current,open_verified,done)
    if type(done)~='function' then return end
    if type(schedule)~='function' or type(open_verified)~='function' then
        return done(nil,'invalid_selection')
    end
    local plan,reason=Office.begin_plan(manifest,assignment,sector,revision,digest,current)
    if not plan then return done(nil,reason) end
    local closed,worker=false,nil
    local batches,selection,index={},nil,1
    local function active() return not closed and current(assignment,revision)==true end
    local function finish(report,why)
        if closed then return end
        closed,worker,plan,batches,selection=true,nil,nil,nil,nil
        return done(report,why)
    end
    local advance
    local function wake() return schedule(advance) end
    advance=function()
        if closed then return end
        if not active() then return finish(nil,'selection_changed') end
        if plan then
            local state,prepared=plan.step(Office.max_plan_step)
            if state=='progress' then return wake() end
            if state~='complete' then return finish(nil,state) end
            plan,selection=nil,prepared
        end
        local next_batch=selection.expected[index]
        if next_batch then
            local opened=false
            local for_open=assert(Receipt.protected_marker(next_batch,digest))
            return open_verified(for_open,active,function(stream,why)
                if closed or opened then return end
                opened=true
                if not active() then return finish(nil,'selection_changed') end
                if stream==nil then return finish(nil,why or 'missing_package') end
                if type(stream)~='table' or type(stream.current)~='function' then
                    return finish(nil,'invalid_office_stream')
                end
                local function still_verified() return active() and stream.current()==true end
                return Office.start({current=still_verified,read_next=stream.read_next},
                    next_batch,digest,schedule,function(batch,replay_error)
                        if not active() then return finish(nil,'selection_changed') end
                        if not batch then return finish(nil,replay_error) end
                        batches[index],index=batch,index+1
                        return wake()
                    end)
            end)
        end
        local qc=GSA.finale_sector_office_preparation
        if not worker then
            local why
            worker,why=qc.begin_sector(batches,sector,active)
            if not worker then return finish(nil,why) end
        end
        local state,report=worker.step(qc.max_step)
        if state=='progress' then return wake() end
        if state~='complete' then return finish(nil,state) end
        if not active() then return finish(nil,'selection_changed') end
        return finish({scope='protected_sector_only',assignment_id=assignment,revision=revision,
            sector=sector,batch_count=#batches,review=report})
    end
    return wake()
end
