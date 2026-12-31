-- Read and georeference a verified, detached HIST-08 Office selection.
-- Host owns the active revision and list; no raw bytes, payment or closeout
-- are published until the whole protected selection has been checked.
-- The bounded prepared Office prototype accepts 7,200 raw returns; this is
-- not a gameplay or original mission limit. No batch is silently omitted.
local O={max_tick_returns=128,max_returns=7200,full_contract_returns=160000}
GSA.rain_recorded_intake=O
local Slice,Ranges,Read=assert(GSA.tunnel_slice),assert(GSA.rain_range_replay),assert(GSA.rain_read_batch)
local function id(value)
    return type(value)=='string' and #value>0 and #value<=96 and not value:find('[^A-Za-z0-9_%-]')
end
local function finite(t) return type(t)=='number' and t>=0 and t<math.huge end
local function ordinal(a,b)
    for i=1,math.min(#a,#b) do
        local x,y=a:byte(i),b:byte(i)
        if x~=y then return x<y end
    end
    return #a<#b
end

local function start(open,assignment,selected,schedule,current,done,limit)
    if not id(assignment) or not Slice.valid_return_array(selected,1,256)
            or current(assignment)~=true then return done(false,'invalid_office_selection') end
    local batches,seen={},{}
    for _,b in ipairs(selected) do
        if type(b)~='table' or not id(b.id) or seen[b.id] or not finite(b.registered_at_s) then
            return done(false,'invalid_office_selection')
        end
        seen[b.id]=true
        batches[#batches+1]={id=b.id,registered_at_s=b.registered_at_s}
    end
    table.sort(batches,function(a,b)
        return a.registered_at_s==b.registered_at_s and ordinal(a.id,b.id) or a.registered_at_s<b.registered_at_s
    end)
    local streams,points,passes,ids={}, {}, {}, {}
    local finished,queued=false,false
    local index,slice_at,return_at,total=1,1,1,0
    local raw,project
    local function fail(reason)
        if finished then return end
        finished=true
        done(false,reason)
    end
    local function valid()
        if finished or current(assignment)~=true then return false end
        for _,stream in ipairs(streams) do
            if stream.is_current()~=true then return false end
        end
        return true
    end
    local advance
    local function wake()
        if finished or queued then return end
        queued=true
        schedule(function() queued=false;advance() end)
    end
    advance=function()
        if not valid() then return fail('office_selection_changed') end
        if not raw then
            local b=batches[index]
            if not b then
                finished=true
                return done(true,{batch_ids=ids,source_passes=passes,points=points,eligible_raw_returns=#points})
            end
            local function inspected(a,bid,answer)
                local answered=false
                open(a,bid,function(stream)
                    if finished or answered then return end
                    answered=true
                    if type(stream)=='table' and type(stream.is_current)=='function' then
                        streams[#streams+1]=stream
                    end
                    answer(stream)
                end)
            end
            Read.start(inspected,assignment,b.id,schedule,function(a) return a==assignment and valid() end,
                function(ok,batch)
                    if finished then return end
                    if not ok or not valid() then return fail('protected_batch_unavailable') end
                    if batch.return_count+total>limit then return fail('office_return_limit') end
                    total=total+batch.return_count
                    raw=batch.slices
                    slice_at,return_at=1,1
                    ids[#ids+1]=b.id
                    wake()
                end)
            return
        end
        local row=raw[slice_at]
        if not row then
            raw,project=nil,nil
            index=index+1
            wake()
            return
        end
        if row.corridor~='waterfront_rain_avenue' or row.rack_needs_calibration then
            slice_at=slice_at+1
            wake()
            return
        end
        local s=row.recorded
        local ok,samples=pcall(function()
            if not project then
                assert(Slice.valid_calibrated_header(s) and Slice.valid_mount(s.mount))
                project=Slice.prepare_return_projection(s,Ranges.solve(s.rain_ranges,s.time_s))
            end
            return project(return_at,math.min(#s.returns,return_at+O.max_tick_returns-1))
        end)
        if not ok then return fail('invalid_recorded_slice') end
        for _,p in ipairs(samples) do
            points[#points+1]={id=p.id,position_enu_m={p.east,p.north,p.up},intensity=p.intensity,
                time_s=p.time_s,number=p.number}
            passes[#passes+1]=index-1
            if #points>limit then return fail('office_return_limit') end
        end
        return_at=return_at+#samples
        if return_at>#s.returns then
            slice_at,return_at,project=slice_at+1,1,nil
        end
        wake()
    end
    wake()
end

-- The prepared review remains capped at 7,200; full intake is a separate
-- private path for future bounded Office stages, not a delivery permission.
function O.start(open,assignment,selected,schedule,current,done)
    return start(open,assignment,selected,schedule,current,done,O.max_returns)
end

function O.start_full(open,assignment,selected,schedule,current,done)
    return start(open,assignment,selected,schedule,current,done,O.full_contract_returns)
end
