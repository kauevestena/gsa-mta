-- Decode exactly the canonical HIST-08 chunk writer's envelope. Output
-- slices are tentative until the final count, identity and EOF agree.
local D = {max_step_bytes=4096}
GSA.rain_chunk_decoder=D
local J,C,Polar,Range=GSA.codec,GSA.rain_chunks,GSA.tunnel_slice,GSA.rain_range_replay
local Field=assert(GSA.rain_field_reference)
local function identifier(s) return type(s)=='string' and #s>=1 and #s<=96 and s:match('^[%w_-]+$') end
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function integer(x,lo,hi) return finite(x) and x>=lo and x<=hi and x%1==0 end

function D.new(assignment,batch)
    if not identifier(assignment) or not identifier(batch) then return nil end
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
    -- Decode one small nested value or scalar, never an entire return array.
    -- The writer has shallow fixed-size mounts, antenna records and returns.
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
        literal('{"assignment_id":'..J.encode(assignment)..',"contract":"HIST-08","id":'..J.encode(batch)..',"slices":[')
        local count,slices,last=0,0,0
        repeat
            local slice={returns={}}
            local row={recorded=slice}
            if slices>0 then literal(',') end
            literal('{"corridor":'); row.corridor=token();assert(row.corridor=='waterfront_rain_avenue')
            literal(',"rack_needs_calibration":'); row.rack_needs_calibration=token();assert(type(row.rack_needs_calibration)=='boolean')
            literal(',"recorded":{"mount":'); slice.mount=token(); assert(Polar.valid_mount(slice.mount))
            literal(',"profile_id":'); slice.profile_id=token(); assert(slice.profile_id=='lidar-l5')
            literal(',"rack_calibrated":'); slice.rack_calibrated=token(); assert(slice.rack_calibrated==not row.rack_needs_calibration)
            literal(',"rain_ranges":'); slice.rain_ranges=token()
            literal(',"returns":[')
            repeat
                if #slice.returns>0 then literal(',') end
                local row=token()
                assert(Polar.valid_measurement(row) and finite(row.azimuth_rad) and finite(row.elevation_rad) and Field.keep_measured_range(row.range_m))
                count=count+1
                assert(count<=48000 and #slice.returns<1024,'too many returns')
                slice.returns[#slice.returns+1]=row
            until peek()~= ','
            literal('],"tick":'); slice.tick=token(); assert(integer(slice.tick,last+1,2^43-1))
            literal(',"time_s":'); slice.time_s=token(); assert(slice.time_s==slice.tick/60)
            Range.solve(slice.rain_ranges,slice.time_s)
            literal('}}')
            last,slices=slice.tick,slices+1
            coroutine.yield('slice',row)
        until peek()~= ','
        literal('],"return_count":'); assert(token()==count,'wrong return count')
        literal(',"schema_version":1,"storage_units":')
        local units=math.floor((count+999)/1000)
        assert(token()==units,'wrong storage units'); literal('}')
        assert(peek()==nil,'trailing bytes')
        return 'complete',{assignment_id=assignment,id=batch,return_count=count,storage_units=units,slice_count=slices}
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
