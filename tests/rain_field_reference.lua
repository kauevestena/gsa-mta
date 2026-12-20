local resource,dir=assert(arg[1]),assert(arg[2])
for _,name in ipairs({'codec','rain_recipe','rain_reference_layout','rain_field_reference'}) do
    dofile(resource..'/core/'..name..'.lua')
end
local J,G=GSA.codec,GSA.rain_field_reference
local function read(name)
    local f=assert(io.open(dir..'/'..name,'rb'))
    local out=J.decode(assert(f:read('*a')))
    assert(f:close())
    return out
end
local inputs,expected=read('inputs.json'),read('expected.json')
assert(inputs.suite=='hist-08-original-field-gate/0.1.0' and expected.suite==inputs.suite and #inputs.probes==21)
local open=G.opening()
assert(open.hour==expected.accepted_start_hour and open.rain_intensity==expected.rain_intensity
    and open.due_after_s==expected.due_after_calendar_s and open.expires_after_s==expected.expires_after_calendar_s)
assert(J.encode(G.profile())==J.encode(expected.field))
for _,case in ipairs(inputs.probes) do
    local row=J.decode(J.encode(inputs.baseline))
    for k,v in pairs(case.set) do row[k]=v end
    local before=J.encode(row)
    local field,calibrated=G.gates(row)
    assert(J.encode({field,calibrated})==J.encode(expected.gates[case.id]),case.id)
    assert(J.encode(row)==before,case.id)
end
local dawn=J.decode(J.encode(inputs.baseline))
dawn.now_s=108000
dawn.expires_at_s=110000
assert(not G.gates(dawn),'daylight must reject an artificially unexpired witness')
for i,hour in ipairs(inputs.night_probes_hour) do assert(G.night(hour)==expected.is_night[i]) end
assert(not G.night(-1) and not G.night(24))
for i,tick in ipairs(inputs.sample_ticks) do assert(J.encode(G.slice(tick))==J.encode(expected.slices[i])) end
local pulses=0
for t=0,11 do pulses=pulses+G.slice(t).pulse_slots end
assert(pulses==1600 and G.slice(-1)==nil and G.slice(4.5)==nil)
local kept={}
for _,r in ipairs(inputs.measured_ranges_m) do if G.keep_measured_range(r) then kept[#kept+1]=r end end
assert(J.encode(kept)==J.encode(expected.ranges_kept_m))
print('GSA_MTA_RAIN_ORIGINAL_FIELD_GATES_PASS 21')

local guest,ped={},{}
local handler,lines
function isElement(v) return v==guest or v==ped end
function getElementType(v) return v==ped and 'ped' or 'player' end
function addCommandHandler(n,h) assert(n=='gsarainpractice' and not handler);handler=h end
function outputChatBox(text,player) assert(player==guest and #text<=256);lines[#lines+1]=text end
function getPlayerAccount() error('prepared field lesson cannot access account state') end
function getElementPosition() error('prepared field lesson cannot read a live location') end
function getPedOccupiedVehicle() error('prepared field lesson cannot inspect a live vehicle') end
function getTime() error('prepared field lesson cannot inspect the live clock or weather') end
dofile(resource..'/server/rain_practice.lua')
lines={}
handler(false,'gsarainpractice','layout','field')
handler(ped,'gsarainpractice','layout','field')
assert(#lines==0)
handler(guest,'gsarainpractice','layout','field')
assert(#lines==4 and lines[1]:find('21:00 in rain. Due after 6.0 hours, expires after 7.5 hours.',1,true))
assert(lines[2]:find('Calm City still needs rain',1,true))
assert(lines[3]:find('L5: 5 scans/s, 6 m return cutoff',1,true))
assert(lines[3]:find('tick 17 the original schedules 144 pulses',1,true))
assert(lines[4]:find('cannot enter Office review',1,true))
print('GSA_MTA_RAIN_ORIGINAL_FIELD_PRACTICE_PASS')
