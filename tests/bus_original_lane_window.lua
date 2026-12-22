local root=assert(arg[1],'resource path required')
local path=assert(arg[2],'shared lane-window fixture required')
dofile(root..'/core/codec.lua')
dofile(root..'/core/bus_lane.lua')

local file=assert(io.open(path,'rb'))
local fixture=assert(GSA.codec.decode(file:read('*a')))
file:close()
assert(fixture.version=='0.1.0' and fixture.mission=='HIST-05')
assert(fixture.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(fixture.day_seconds==86400 and fixture.opens_at_second==36000 and fixture.closes_at_second==57600)
assert(#fixture.cases==12)

local B=assert(GSA.bus_lane)
-- These are original ENU probes inside and just outside the Port lane.
local inside,outside={500900,7401070,100},{500903,7401070,100}
assert(B.contains(inside) and not B.contains(outside))
local seen={}
for _,row in ipairs(fixture.cases) do
    assert(not seen[row.id])
    seen[row.id]=true
    local current=row.inside and inside or outside
    local candidate=row.candidate_inside and inside or outside
    -- The fixture carries original calendar seconds; the MTA core takes
    -- seconds of day, as supplied by the game clock adapter.
    local seconds=row.calendar_seconds%fixture.day_seconds
    assert(B.is_open(seconds)==row.open,row.id..': clock')
    local moved,move_reason=B.may_move(current,candidate,seconds,row.sandbox)
    assert(moved==row.entry_allowed,row.id..': movement')
    if moved then
        assert(move_reason==nil,row.id..': unexpected movement reason')
    else
        assert(move_reason=='survey_window_closed',row.id..': movement reason')
    end
    local captured,reason=B.capture_location(current,seconds)
    local result=captured and 'place_and_time_pass' or
        ({survey_window_closed='window_closed',use_bus_lane='outside_lane'})[reason]
    assert(result==row.capture_here,row.id..': capture location')
end
assert(seen['at-closing-exit'] and seen['sandbox-inside-after-hours'] and seen['second-day-closing'])
print('GSA_MTA_ORIGINAL_BUS_LANE_WINDOW_PASS 12')
