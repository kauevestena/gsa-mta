local resource,fixtures=arg[1] or 'resources/gsa',assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/rain_reference_layout.lua')
dofile(resource..'/core/rain_office_closeout.lua')
local C,J=GSA.rain_office_closeout,GSA.codec
local function read(name)
    local file=assert(io.open(fixtures..'/'..name..'.json','rb'))
    local raw=file:read('*a')
    file:close()
    return J.decode(raw)
end
local inputs,expected=read('inputs'),read('expected')
assert(inputs.suite=='hist-08-original-office-closeout/0.1.0' and inputs.suite==expected.suite)
assert(inputs.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #inputs.cases==8)
for _,row in ipairs(inputs.cases) do
    local untouched=J.encode(row)
    local report,want=C.review(row),expected.reports[row.id]
    assert(report and want,row.id)
    for _,key in ipairs({'report_available','format_valid','passed','removed_by_recipe','next'}) do
        -- The shared null sentinel represents a field absent from a
        -- review that never began; false is a distinct measured verdict.
        local value=want[key]
        if value==J.null then value=nil end
        assert(report[key]==value,row.id..': '..key)
    end
    assert(J.encode(row)==untouched,row.id..' mutated the input summary')
end
assert(not C.review({}) and not C.review({protected_batches=-1}))
print('GSA_MTA_RAIN_ORIGINAL_OFFICE_CLOSEOUT_PASS 8')

local handler,lines
local guest={}
function isElement(v) return v==guest end
function getElementType() return 'player' end
function addCommandHandler(n,h) assert(n=='gsarainpractice' and not handler);handler=h end
function outputChatBox(msg,p) assert(p==guest and #msg<=256);lines[#lines+1]=msg end
function getPlayerAccount() error('prepared closeout cannot inspect a player account') end
function setAccountData() error('prepared closeout cannot change progress') end
dofile(resource..'/server/rain_practice.lua')
lines={}
handler(false,'gsarainpractice','layout','closeout')
assert(#lines==0)
handler(guest,'gsarainpractice','layout','closeout')
assert(#lines==3 and lines[1]:find('same protected upload',1,true))
assert(lines[2]:find('210 removed by the recipe, 50 more outside',1,true))
assert(lines[3]:find('does not submit anything or pay Coords',1,true))
print('GSA_MTA_RAIN_ORIGINAL_OFFICE_CLOSEOUT_PRACTICE_PASS')
