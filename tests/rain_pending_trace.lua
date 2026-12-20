local source,fixtures=assert(arg[1]),assert(arg[2])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
        'rain_reference_layout','rain_range_replay','rain_field_reference',
        'rain_recipe','rain_polar_replay','rain_protected_input','rain_pending_trace'}) do
    dofile(source..'/core/'..name..'.lua')
end
local P,J=GSA.rain_pending_trace,GSA.codec
local function read(name)
    local f=assert(io.open(fixtures..'/'..name..'.json','rb'))
    local s=f:read('*a'); f:close(); return J.decode(s)
end
local inputs,expected=read('inputs'),read('expected')
assert(inputs.suite=='hist-08-original-pending-trace/0.1.0' and inputs.suite==expected.suite)
assert(inputs.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local site=GSA.rain_reference_layout.read()
local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
    rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m=site.centerline[1],
    rack_needs_calibration=false}
local function frame(tick, ranges)
    local packet=GSA.rain_range_replay.reference_packet()
    local returns={}
    for i,m in ipairs(ranges) do
        returns[i]={azimuth_rad=i/10,elevation_rad=0,range_m=m,intensity=.5,number=1,total=1,rain=(i==2)}
    end
    return {tick=tick,ranges=packet,returns=returns}
end
local counted=0
for id,trace in pairs(inputs.traces) do
    local pending,slices,protected,free=(table.unpack or unpack)(trace.initial)
    local skipped=0
    for idx,step in ipairs(trace.slices) do
        local f=frame(step[1],step[2])
        field.rack_needs_calibration=step[3]
        local vehicle={pending_returns=pending,pending_slices=slices,protected_returns=protected,
            free_units=free,remaining_autonomy_s=step[4],gimbalina_fled=step[5]}
        local before=J.encode({field,f,vehicle})
        local r,reason=P.prepare(field,f,vehicle)
        local ids,calibration,units={},J.null,0
        if r then
            reason='append'
            pending,slices,units=r.pending_returns,r.pending_slices,r.units_taken
            free=free-units
            local row=r.pending
            calibration=row.rack_needs_calibration
            assert(row.recorded.rack_calibrated==not calibration)
            assert(row.recorded.mount.lever_arm_body_m[3]==2 and row.recorded.profile_id=='lidar-l5')
            local kept={}
            for _,measurement in ipairs(f.returns) do
                if measurement.range_m<=6 then kept[#kept+1]=measurement end
            end
            assert(J.encode(row.recorded.returns)==J.encode(kept))
            local pose=GSA.rain_range_replay.solve(row.recorded.rain_ranges,row.recorded.time_s)
            for _,measurement in ipairs(GSA.tunnel_slice.project_returns(row.recorded,pose)) do
                ids[#ids+1]=measurement.id
            end
            row.recorded.returns[1].range_m=0
            row.recorded.rain_ranges.front.origin=0
        elseif reason=='capacity' then
            skipped=skipped+1
        end
        local actual={reason,pending,slices,units,skipped,ids,calibration}
        assert(J.encode(expected.traces[id][idx])==J.encode(actual),id..' step '..idx)
        assert(J.encode({field,f,vehicle})==before,'input alias or mutation')
        counted=counted+1
    end
end
assert(counted==9)
print('GSA_MTA_RAIN_ORIGINAL_PENDING_TRACE_PASS 9')

local v={pending_returns=0,pending_slices=0,protected_returns=0,free_units=1,
    remaining_autonomy_s=40,gimbalina_fled=false}
field.rack_needs_calibration=false
field.platform='van'
local f=frame(71,{5.5,6.01,5.6})
local result=assert(P.prepare(field,f,v))
assert(result.units_taken==1 and result.pending_returns==2 and result.pending_slices==1)
assert(result.pending.recorded.mount.lever_arm_body_m[3]==2.4)
local o=GSA.rain_protected_input
local artifact={id='demo',registered_at_s=1,stage='pending',committed=false,contract='HIST-08',slices={result.pending}}
local snapshot={contract='HIST-08',machine_protected_batch_ids={'demo'},artifacts={artifact}}
assert(not assert(o.replay(snapshot,'unfiltered')).available)
artifact.stage,artifact.committed='protected',true
local eligible=assert(o.replay(snapshot,'unfiltered'))
assert(eligible.available and eligible.format_valid and eligible.report.input_count==2)
field.rain=false
local rejected,why=P.prepare(field,f,v)
assert(not rejected and why=='field_gate')
print('GSA_MTA_RAIN_PENDING_TO_PROTECTED_REPLAY_PASS')

local guest,ped,other={}, {}, {}
local handler
local lines={}
function addCommandHandler(n,h) assert(n=='gsarainpractice' and not handler);handler=h end
function isElement(x) return x==guest or x==ped or x==other end
function getElementType(x) return x==ped and 'ped' or 'player' end
function outputChatBox(msg,to)
    assert(to==guest or to==other)
    assert(#msg<=256)
    lines[to]=lines[to] or {}
    lines[to][#lines[to]+1]=msg
end
function getElementPosition() error('pending example accessed a live map coordinate') end
function getPlayerAccount() error('pending example accessed a live account') end
function triggerClientEvent() error('prepared pending drill ran a live action') end
dofile(source..'/server/rain_practice.lua')
handler(false,'gsarainpractice','layout','pending')
handler(ped,'gsarainpractice','layout','pending')
assert(next(lines)==nil)
handler(guest,'gsarainpractice','layout','pending')
assert(#lines[guest]==4 and not lines[other])
assert(lines[guest][1]:find('999 pending',1,true))
assert(lines[guest][2]:find('6.000 m counts. Now 1000 pending; 0 extra',1,true))
assert(lines[guest][3]:find('it is rejected; 1000 stay pending',1,true))
assert(lines[guest][4]:find('flagged rack slice cannot count',1,true))
handler(other,'gsarainpractice','layout','pending')
assert(J.encode(lines[other])==J.encode(lines[guest]))
print('GSA_MTA_RAIN_PENDING_PRACTICE_PASS')
