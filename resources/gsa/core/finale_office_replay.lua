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
