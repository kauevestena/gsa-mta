-- Decode the canonical protected HIST-11 envelope a few KB at a time.
-- Decoded slices remain provisional until the sealed stream reaches EOF.
local D={max_step_bytes=4096}
GSA.finale_office_decoder=D
local J,C,Slice,Receipt=GSA.codec,GSA.finale_sector_chunks,GSA.finale_sector_slice,GSA.finale_campaign_receipt
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function integer(x,lo,hi) return finite(x) and x>=lo and x<=hi and x%1==0 end

function D.new(expected,digest)
    if type(digest)~='function' then return nil end
    local identity=Receipt.protected_marker(expected,digest)
    if not identity then return nil end
    local assignment,batch,sector=identity.assignment_id,identity.id,identity.sector
    local known_returns,known_slices,units=identity.return_count,identity.slice_count,identity.storage_units
    local data,pos,budget,total='',1,0,0
    local waiting,ended,closed=false,false,false
    local function peek()
        while pos>#data and not ended do
            waiting=true
            coroutine.yield('input')
        end
        if pos<=#data then return data:sub(pos,pos) end
    end
    local function take()
        local c=assert(peek(),'truncated bytes')
        if budget==0 then coroutine.yield('progress') end
        budget,pos=budget-1,pos+1
        return c
    end
    local function literal(want)
        for i=1,#want do assert(take()==want:sub(i,i),'wrong envelope') end
    end
    -- Limit tokens to one antenna record, mount, camera frame or return.
    local function token()
        local parts, depth, quote, escape={},0,false,false
        local first=assert(peek(),'missing token')
        local structured=first=='{' or first=='[' or first=='"'
        repeat
            local next_byte=peek()
            if not structured and (not next_byte or next_byte==',' or next_byte==']' or next_byte=='}') then break end
            local c=take()
            parts[#parts+1]=c
            assert(#parts<=1024,'object too large')
            if quote then
                if escape then escape=false
                elseif c=='\\' then escape=true
                elseif c=='"' then quote=false end
            elseif c=='"' then quote=true
            elseif c=='{' or c=='[' then depth=depth+1; assert(depth<=8,'nested object')
            elseif c=='}' or c==']' then depth=depth-1; assert(depth>=0) end
        until structured and depth==0 and not quote
        local raw=table.concat(parts)
        local value=J.decode(raw)
        assert(J.encode(value)==raw,'noncanonical value')
        return value
    end
    local parser=coroutine.create(function()
        literal('{"assignment_id":'..J.encode(assignment)..',"contract":"HIST-11","id":'..J.encode(batch)
            ..',"return_count":'..J.encode(known_returns)..',"schema_version":1,"sector":'
            ..J.encode(sector)..',"slice_count":'..J.encode(known_slices)..',"slices":[')
        local count,frames,last=0,0,0
        for ordinal=1,known_slices do
            if ordinal>1 then literal(',') end
            local slice={returns={}}
            literal('{"finale_ranges":'); slice.finale_ranges=token()
            literal(',"mount":'); slice.mount=token()
            literal(',"p'); local field=assert(peek())
            if field=='a' then
                literal('avement_frame":')
                slice.pavement_frame=token()
                assert(type(slice.pavement_frame)=='table','invalid camera')
                frames=frames+1
                literal(',"p')
            end
            literal('rofile_id":'); slice.profile_id=token()
            literal(',"rack_calibrated":'); slice.rack_calibrated=token()
            literal(',"returns":[')
            if peek()~=']' then
                repeat
                    if #slice.returns>0 then literal(',') end
                    local row=token()
                    assert(Slice.valid_raw_return(row),'invalid range')
                    assert(count<known_returns and #slice.returns<1024,'too many returns')
                    count=count+1
                    slice.returns[#slice.returns+1]=row
                until peek()~=','
            else
                assert(slice.pavement_frame,'empty lidar-only slice')
            end
            literal('],"tick":'); slice.tick=token(); assert(integer(slice.tick,last+1,2^43-1))
            literal(',"time_s":'); slice.time_s=token(); literal('}')
            local ranges=Slice.validate_raw_header(slice)
            assert(ranges.corridor==sector,'different sector')
            last=slice.tick
            coroutine.yield('slice',slice)
        end
        assert(count==known_returns,'wrong return count')
        literal('],"storage_units":'..J.encode(units)..'}')
        assert(peek()==nil,'trailing bytes')
        return 'complete',{assignment_id=assignment,id=batch,sector=sector,sha256=identity.sha256,
            return_count=count,slice_count=known_slices,storage_units=units,frame_count=frames}
    end)
    return {
        feed=function(bytes)
            if closed or ended or not waiting then return false end
            if bytes==nil then
                ended=true
            elseif type(bytes)=='string' and #bytes>=1 and #bytes<=C.max_chunk_bytes and total+#bytes<=2048*C.max_chunk_bytes then
                data,pos,total=bytes,1,total+#bytes
            else return false end
            waiting=false
            return true
        end,
        step=function(limit)
            if closed then return 'closed' end
            if not integer(limit,1,D.max_step_bytes) then return 'invalid_budget' end
            if waiting then return 'input' end
            budget=limit
            local ok,status,value=coroutine.resume(parser)
            if not ok then closed=true; return 'invalid' end
            if status=='complete' then closed=true end
            return status,value,limit-budget
        end
    }
end
