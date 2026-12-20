local resource,path=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/rain_calendar_window.lua')
local J,C=GSA.codec,GSA.rain_calendar_window
local f=assert(io.open(path,'rb'))
local d=J.decode(f:read('*a'));f:close()
assert(d.suite=='hist-08-calendar-window/0.1.0')
assert(d.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(C.acceptance_s==d.accepted_s and #d.cases==5)
local aliases={midnight='midnight',['exactly-at-03']='due',['half-hour-late']='late',
    ['exactly-at-0430']='edge',['after-0430']='expired'}
for _,case in ipairs(d.cases) do
    local office,window,fraction,elapsed=C.example(aliases[case.id])
    assert(office==case.office_s and window==case.window and elapsed==case.elapsed_s,case.id)
    if case.late_coords_fraction==J.null then assert(fraction==nil)
    else assert(math.abs(fraction-case.late_coords_fraction)<1e-12) end
end
assert(C.compare(d.accepted_s,0)==nil) -- midnight is not time of day zero
assert(C.compare(d.accepted_s,math.huge)==nil)
assert(C.compare(d.accepted_s,d.accepted_s-1)==nil)
assert(C.compare(d.accepted_s,d.accepted_s+d.recommended_elapsed_s)=='on_time')
assert(C.compare(d.accepted_s,d.accepted_s+d.recommended_elapsed_s+.1)=='late')
assert(C.compare(d.accepted_s,d.accepted_s+d.expiry_elapsed_s)=='late')
assert(C.compare(d.accepted_s,d.accepted_s+d.expiry_elapsed_s+.1)=='expired')
local handler,chat=nil,{}
local a,b,c={kind='player'},{kind='player'},{kind='vehicle'}
function addCommandHandler(n,h) assert(n=='gsarainpractice');handler=h end
function isElement(e) return e==a or e==b or e==c end
function getElementType(e) return e.kind end
function outputChatBox(line,owner) assert(#line<256);chat[#chat+1]={line,owner} end
function getPlayerAccount() error('practice cannot read an account') end
function setAccountData() error('practice cannot write an account') end
function getTime() error('practice cannot read the server clock') end
function getElementPosition() error('practice cannot read deployed position') end
dofile(resource..'/server/rain_practice.lua')
local function run(who,n,want,...)
    local start=#chat+1
    handler(who,'gsarainpractice',...)
    assert(#chat==start-1+n)
    if n>0 then
        assert(chat[start][1]:find(want,1,true),chat[start][1])
        for i=start,#chat do assert(chat[i][2]==who) end
        if n==2 then assert(chat[start+1][1]:find('Office attempt, not capture or upload',1,true)) end
    end
end
run(a,2,'00:00 | 3 h since acceptance at 21:00','deadline','midnight')
run(b,2,'03:00 | On time','deadline','due')
run(a,2,'03:30 | Still in the window: 2.5% late reduction in Coords, not XP','deadline','late')
run(b,2,'04:30 | Still in the window: 7.5% late reduction in Coords, not XP','deadline','edge')
run(a,2,'04:30:01 | Outside the delivery window','deadline','expired')
run(a,1,'Use /gsarainpractice deadline','deadline')
run(a,1,'Use /gsarainpractice deadline','deadline','invalid')
run(a,1,'Use /gsarainpractice deadline','deadline','edge','extra')
run(c,0,'','deadline','edge')
print('GSA_MTA_RAIN_CALENDAR_WINDOW_PRACTICE_PASS 5')
