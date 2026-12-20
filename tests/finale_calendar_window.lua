local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/finale_sector_field.lua')
local J,Field=GSA.codec,GSA.finale_sector_field
local function read(name)
    local f=assert(io.open(fixture..'/'..name..'.json','rb'))
    local raw=f:read('*a');f:close();return J.decode(raw)
end
local d,w=read('inputs'),read('expected')
assert(d.suite==w.suite and d.suite=='hist-11-calendar-window/0.1.0' and #d.cases==8)
assert(d.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.clock=='in_game_calendar_seconds' and d.mission=='HIST-11')
for _,case in ipairs(d.cases) do
    local state,factor=Field.calendar_window(case.accepted_s,case.office_s)
    local expected=assert(w.cases[case.id])
    assert(state==expected.window,case.id)
    if state=='expired' then
        assert(factor==nil and expected.late_coords_fraction==J.null)
    else
        assert(math.abs(factor-expected.late_coords_fraction)<1e-12,case.id)
    end
end
assert(not Field.calendar_window(-1,0) and not Field.calendar_window(0,-1))
assert(not Field.calendar_window(22,21) and not Field.calendar_window(math.huge,math.huge))
local a,b,vehicle={kind='player'},{kind='player'},{kind='vehicle'}
local handler,chat=nil,{}
function addCommandHandler(n,h) assert(n=='gsafinalepractice');handler=h end
function isElement(e) return e==a or e==b or e==vehicle end
function getElementType(e) return e.kind end
function outputChatBox(line,owner)
    assert(#line < 256)
    chat[#chat+1]={line,owner}
end
function getPlayerAccount() error('prepared drill cannot read accounts') end
function setAccountData() error('prepared drill cannot write accounts') end
function getTime() error('prepared drill cannot read the live calendar') end
dofile(resource..'/server/finale_practice.lua')
local function run(player, n, text, ...)
    local first=#chat+1
    handler(player,'gsafinalepractice',...)
    assert(#chat==first-1+n)
    if n>0 then
        assert(chat[first][1]:find(text,1,true),chat[first][1])
        for i=first,#chat do assert(chat[i][2]==player) end
        if n==2 then assert(chat[first+1][1]:find('Quality still must pass.',1,true)) end
    end
end
run(a,2,'on time','deadline','due')
run(b,2,'2.5% late reduction','deadline','late')
run(a,2,'30.0% late reduction','deadline','edge')
run(b,2,'expired','deadline','expired')
run(a,1,'Use /gsafinalepractice deadline','deadline','unknown')
run(a,1,'Use /gsafinalepractice deadline','deadline','late','extra')
run(vehicle,0,'','deadline','due')
run(false,0,'','deadline','expired')
print('GSA_MTA_FINALE_CALENDAR_WINDOW_PASS 8')
