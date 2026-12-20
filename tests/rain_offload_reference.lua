local resource,fixtures=assert(arg[1]),assert(arg[2])
for _,name in ipairs({'codec','rain_reference_layout','rain_offload_reference'}) do
    dofile(resource..'/core/'..name..'.lua')
end
local R,J,L=GSA.rain_offload_reference,GSA.codec,GSA.rain_reference_layout
local function read(name)
    local f=assert(io.open(fixtures..'/'..name..'.json','rb'))
    local raw=f:read('*a')
    f:close()
    return J.decode(raw)
end
local data,expected=read('inputs'),read('expected')
assert(data.suite=='hist-08-original-offload/0.1.0' and data.suite==expected.suite and #data.cases==14)
assert(data.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local pads=L.read().pads
for _,case in ipairs(data.cases) do
    local row=J.decode(J.encode(data.base))
    for key,value in pairs(case.set) do row[key]=value end
    row.generic_markers={}
    if row.pad~=J.null then
        local pad=pads[row.pad]
        row.position_enu_m={}
        for i=1,3 do row.position_enu_m[i]=pad[i]+row.offset_enu_m[i] end
    else
        -- Illustrative fixture marker only; not an additional real map unload.
        row.position_enu_m=row.global_unload_offset
        row.generic_markers={{0,0,0}}
    end
    local unchanged=J.encode(row)
    local result,remaining=R.preview(row)
    assert(J.encode({result,remaining})==J.encode(expected.results[case.id]),case.id)
    assert(J.encode(row)==unchanged,case.id..' mutated prepared custody')
end
assert(not R.near({0,0,math.huge},{{0,0,0}}))
assert(not R.preview({active_contract=true,pending_returns=-1}))
print('GSA_MTA_RAIN_ORIGINAL_OFFLOAD_GATES_PASS 14')
local guest,lines={},{}
local handler
function addCommandHandler(command,call) assert(command=='gsarainpractice' and not handler);handler=call end
function isElement(v) return v==guest end
function getElementType() return 'player' end
function outputChatBox(msg,p) assert(p==guest and #msg<=256);lines[#lines+1]=msg end
function getElementPosition() error('prepared offload must not use a live position') end
function getPlayerAccount() error('prepared offload must not use a live account') end
dofile(resource..'/server/rain_practice.lua')
handler(false,'gsarainpractice','layout','offload')
assert(#lines==0)
handler(guest,'gsarainpractice','layout','offload')
assert(#lines==3)
assert(lines[1]:find('8.00 m above qualifies; 8.01 m above does not',1,true))
assert(lines[2]:find('10 m horizontally',1,true))
assert(lines[3]:find('keeps all 64 pending returns',1,true))
print('GSA_MTA_RAIN_ORIGINAL_OFFLOAD_PRACTICE_PASS')
