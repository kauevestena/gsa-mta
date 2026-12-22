local root=assert(arg[1],'resource path required')
local path=assert(arg[2],'shared bus-delivery clock fixture required')
dofile(root..'/core/codec.lua')
dofile(root..'/core/bus_lane.lua')

local file=assert(io.open(path,'rb'))
local fixture=assert(GSA.codec.decode(file:read('*a')))
file:close()
assert(fixture.version=='0.1.0' and fixture.mission=='HIST-05')
assert(fixture.scope=='original_elapsed_contract_clock_only')
assert(fixture.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#fixture.cases==7)

local lane=assert(GSA.bus_lane)
local accepted=fixture.accepted_calendar_seconds
local plan=assert(lane.delivery_clock_plan(accepted))
assert(plan.due_s==accepted+fixture.due_after_seconds)
assert(plan.expires_s==accepted+fixture.expires_after_seconds)
local seen={}
for _,row in ipairs(fixture.cases) do
    assert(not seen[row.id],'duplicate fixture case')
    seen[row.id]=row
    assert(lane.is_open(row.calendar_seconds%86400)==row.lane_open,row.id..': lane clock')
    assert(lane.delivery_clock_status(accepted,row.calendar_seconds)==row.delivery_clock,row.id..': delivery clock')
end
local boundary=assert(seen['expiry-at-reopening'])
local after=assert(seen['one-second-after-expiry'])
assert(boundary.calendar_seconds==plan.following_s and boundary.calendar_seconds==plan.expires_s)
assert(boundary.lane_open and boundary.delivery_clock=='late' and plan.following_status=='late')
assert(after.calendar_seconds==boundary.calendar_seconds+1 and after.lane_open and after.delivery_clock=='expired')
print('GSA_MTA_ORIGINAL_BUS_DELIVERY_CLOCK_PASS 7')
