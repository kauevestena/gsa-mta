-- Bridge one verified protected stream to a complete batch for future
-- Office delivery. No reconstruction, review, payout or mission step here.
local R={max_tick_bytes=8192,max_tick_steps=24}
GSA.rain_read_batch=R
local Decoder=assert(GSA.rain_chunk_decoder)

function R.start(open_protected,assignment,id,schedule,current,done)
    local decoder=Decoder.new(assignment,id)
    if not decoder then return done(false,'invalid_batch') end
    if current(assignment)~=true then return done(false,'assignment_changed') end
    local slices={}
    local finished,queued,opened=false,false,false
    local stream
    local function fail(why)
        if finished then return end
        finished,slices=true,nil
        done(false,why)
    end
    local function valid()
        return not finished and current(assignment)==true and stream.is_current()==true
    end
    local advance
    local function wake()
        if finished or queued then return end
        queued=true
        schedule(function()
            queued=false
            advance()
        end)
    end
    advance=function()
        if finished then return end
        if not valid() then return fail('protection_changed') end
        local remain=R.max_tick_bytes
        for _=1,R.max_tick_steps do
            if remain==0 then break end
            local event,value,consumed=decoder.step(math.min(remain,Decoder.max_step_bytes))
            remain=remain-(consumed or 0)
            if event=='input' then
                local answered=false
                stream.read_next(function(ok,bytes)
                    if finished or answered then return end
                    answered=true
                    if not valid() then return fail('protection_changed') end
                    if not ok or not decoder.feed(bytes) then return fail('chunk_unreadable') end
                    wake()
                end)
                return
            elseif event=='slice' then
                slices[#slices+1]=value
            elseif event=='complete' then
                if not valid() then return fail('protection_changed') end
                if value.slice_count~=#slices then return fail('invalid_batch') end
                finished=true
                return done(true,{assignment_id=assignment,contract='HIST-08',id=id,slices=slices,return_count=value.return_count})
            elseif event~='progress' then return fail('invalid_batch') end
        end
        wake()
    end
    open_protected(assignment,id,function(value)
        if finished or opened then return end
        opened=true
        if type(value)~='table' or type(value.read_next)~='function' or type(value.is_current)~='function' then
            return fail('no_protected_batch')
        end
        stream=value
        wake()
    end)
end
