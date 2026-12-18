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
