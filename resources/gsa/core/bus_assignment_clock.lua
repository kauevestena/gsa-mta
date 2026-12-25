-- Assignment-local calendar; distinct from physical sensor time and the
-- server's wrapping time-of-day. No campaign state or reward is changed.
local M={}
GSA.bus_assignment_clock=M
local Clock=GSA.optional_contract_clock
local function integer(v,lo,hi)
    return type(v)=='number' and v>=lo and v<=hi and v%1==0
end
function M.valid(value)
    if type(value)~='table' or value.schema~=1
        or not integer(value.accepted_s,0,86340) or value.accepted_s%60~=0
        or not Clock.valid(value.elapsed) then return false end
    return true
end
function M.new(hour,minute,minute_ms)
    if not integer(hour,0,23) or not integer(minute,0,59) then return nil end
    local elapsed=Clock.new(minute_ms)
    if not elapsed then return nil end
    return {schema=1,accepted_s=(hour*60+minute)*60,elapsed=elapsed}
end
function M.sample(value,before,now)
    if not M.valid(value) then return nil,'invalid_calendar' end
    local elapsed,why=Clock.sample(value.elapsed,before,now)
    if not elapsed then return nil,why end
    return {schema=1,accepted_s=value.accepted_s,elapsed=elapsed}
end
function M.view(value)
    if not M.valid(value) then return nil end
    local now=value.accepted_s+Clock.game_seconds(value.elapsed)
    local status=GSA.bus_lane.delivery_clock_status(value.accepted_s,now)
    return {calendar_s=now,second_of_day=now%86400,
        due_s=value.accepted_s+30*3600,expires_s=value.accepted_s+36*3600,
        status=status,expired=status=='expired',lane_open=GSA.bus_lane.is_open(now%86400)}
end
return M
