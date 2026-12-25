local base, fixture_path = assert(arg[1]), assert(arg[2])
dofile(base..'/core/codec.lua')
dofile(base..'/core/park_sprint.lua')
dofile(base..'/core/park_preview_clock.lua')
dofile(base..'/core/park_practice_records.lua')
local f = assert(io.open(fixture_path,'rb'))
local fixture = assert(GSA.codec.decode(f:read('*a'))); f:close()

local listeners, commands, blocked, text, lines = {}, {}, 0, {}, {}
local chat, console, menu, panel, vehicle, dead = false,false,false,false,false,false
root,localPlayer = {},{}
function addEventHandler(name, source, fn) assert(source==root); listeners[name]=fn end
function addCommandHandler(name, fn) commands[name]=fn end
function cancelEvent() blocked=blocked+1 end
local focused=true
function isMTAWindowFocused() return focused end
function isMTAWindowActive() return chat or console or menu or panel end
function isPedInVehicle(p) assert(p==localPlayer); return vehicle end
function isPedDead(p) assert(p==localPlayer); return dead end
function outputChatBox(t) text[#text+1]=t end
function guiGetScreenSize() return 1280,720 end
function dxDrawRectangle() end
function dxDrawLine(...) lines[#lines+1]={...} end
function dxDrawText(t) text[#text+1]=t end
function tocolor() return 1 end
local disk, writes = {},0
local function private(path)
    assert(path:match('^@gsa%-park%-practice%-v1%-bicycle%-[12]%.txt$'))
    return path
end
function fileExists(path) return disk[private(path)]~=nil end
function fileOpen(path,ro)
    assert(ro==true)
    if not fileExists(path) then return false end
    return {path=path,data=disk[path],read=true}
end
function fileGetSize(stream) assert(not stream.closed); return #stream.data end
function fileRead(stream,n) assert(stream.read and not stream.closed); return stream.data:sub(1,n) end
function fileCreate(path) private(path); return {path=path,data=''} end
function fileWrite(stream,data)
    assert(not stream.read and not stream.closed)
    writes=writes+1
    stream.data=stream.data..data
    return #data
end
function fileFlush(stream)
    assert(not stream.read and not stream.closed)
    disk[stream.path]=stream.data
    return true
end
function fileClose(stream) assert(not stream.closed); stream.closed=true; return true end
local new = GSA.park_preview_clock.new
local active
GSA.park_preview_clock.new = function() active = new(); return active end
dofile(base..'/client/park_preview.lua')
local open=function(...) commands.gsaparkpreview('gsaparkpreview',...) end
local press = listeners.onClientKey
local tick = listeners.onClientPreRender
local paint = listeners.onClientRender
local focus = listeners.onClientMTAFocusChange
local dt = 1000/60
press('w',true); assert(blocked==0 and not active)
vehicle=true; open(); assert(not active and text[1]:find('on foot',1,true))
vehicle=false; open('unused'); assert(not active)
open(); assert(active and active.score().state=='ready')
text={}; paint()
local shown=table.concat(text,'|')
assert(shown:find('Gold target: 20.00 s',1,true) and not shown:find('Practice best:',1,true))
for _,m in ipairs({'Closed-course diagram','CALDO DE CANA','CAFÉ DO PARQUE','OFICINA PEDAL','Backspace Close'}) do
    assert(shown:find(m,1,true),m)
end
-- Original HUD floors the percentage. Near misses must not look like
-- a passing 95% even when one-decimal rounding would show 95.0.
local actual_score=active.score
for _,case in ipairs({{0,0,0},{1899,2000,94},{1900,2000,95},{1901,2000,95}}) do
    active.score=function()
        local r=actual_score()
        r.stable,r.samples=case[1],case[2]
        return r
    end
    text={};paint()
    local label=('%d%% steady (95%% needed)'):format(case[3])
    assert(table.concat(text,'|'):find(label,1,true),label)
end
active.score=actual_score
assert(active.score().samples==0 and active.score().stable==0)
print('GSA_MTA_PARK_PREVIEW_STEADINESS_DISPLAY_PASS 4')
local before = blocked
press('w',true); press('w',false); assert(blocked==before+1)
press('w',true); focused=false; focus(false); tick(dt); focused=true; focus(true)
assert(active.pose()[1]==-7)
-- A stopped bike on the starting grid points east, and the computed
-- distances are current local offsets rather than credited progress.
text,lines={},{}
paint()
shown=table.concat(text,'|')
assert(shown:find('Next: Start  |  7.0 m ahead  |  aligned',1,true))
local shaft=lines[#lines-2]
assert(shaft[3]-shaft[1]>12 and math.abs(shaft[4]-shaft[2])<1e-8)
press('a',true); tick(dt); press('a',false)
text,lines={},{}
paint()
shaft=lines[#lines-2]
assert(shaft[3]>shaft[1] and shaft[4]<shaft[2])
assert(active.score().state=='ready' and active.score().gate==0)
press('r',true)
print('GSA_MTA_PARK_PREVIEW_HEADING_PASS')
for _,overlay in ipairs({'chat','console','menu','panel'}) do
    if overlay=='chat' then chat=true elseif overlay=='console' then console=true
    elseif overlay=='menu' then menu=true else panel=true end
    local prior=blocked; local x=active.pose()[1]
    press('w',true); tick(dt); assert(blocked==prior and active.pose()[1]==x)
    text={}; paint(); assert(#text==0)
    chat,console,menu,panel=false,false,false,false
end
-- Endpoint is centred but the actual crossing is outside either edge.
for _,direction in ipairs({1,-1}) do
    local run = GSA.park_sprint.new()
    assert(not run.missed_gate())
    assert(run.step(1,{-1,0},{1,0},'bicycle',0,0,false))
    assert(run.step(1,{43,-6.6+6.6*direction},{45,-6.6},'bicycle',0,0,false))
    local miss=assert(run.missed_gate())
    assert(run.summary().state=='missed_gate' and miss.index==2)
    assert(math.abs(miss.offset-3.3*direction)<1e-9 and miss.half_width==2.05)
    miss.offset=0
    assert(math.abs(run.missed_gate().offset-3.3*direction)<1e-9)
end
-- No gold target while timing is underway, before a practice record exists.
press('r',true)
press('w',true)
for i=1,180 do
    tick(dt)
    if active.score().state=='riding' then break end
end
assert(active.score().state=='riding')
text={};paint()
assert(not table.concat(text,'|'):find('Gold target:',1,true))
press('w',false)
press('r',true)
text={};paint()
assert(table.concat(text,'|'):find('Gold target: 20.00 s',1,true) and writes==0)
local misses,qualified,best=0,0,nil
local bank_witnesses=0
for i, trace in ipairs(fixture.traces) do
    press('r',true)
    local expected_bank=0
    assert(active.body_bank()==0)
    for _, control in ipairs(trace.inputs) do
        press('w',control[2]==1); press('s',control[2]==-1)
        press('space',control[3]==1); press('a',control[4]==1); press('d',control[4]==-1)
        for _=1,control[1] do
            local state=active.score().state
            local prior=active.pose()
            tick(dt)
            if state=='ready' or state=='riding' then
                local after=active.pose()
                expected_bank=GSA.park_sprint.body_roll('bicycle',state=='riding',
                    prior[3],after[3],1/60,after[4],control[4],expected_bank)
            end
            assert(math.abs(active.body_bank()-math.deg(expected_bank))<1e-8)
            if state=='riding' and math.abs(expected_bank)>0.05 then bank_witnesses=bank_witnesses+1 end
        end
    end
    text={}
    paint()
    local pitch,roll=active.head()
    local expected=('Last head sample (pitch / roll): %+.1f° / %+.1f°  |  Body bank: %+.1f°')
        :format(pitch,roll,math.deg(expected_bank))
    assert(table.concat(text,'|'):find(expected,1,true))
    assert(active.score().state==trace.outcome.state)
    assert(math.abs(active.score().seconds-trace.outcome.seconds)<1e-9)
    assert(active.score().medal==trace.outcome.medal)
    if trace.outcome.state=='finished' then
        qualified=qualified+1
        best=best and math.min(best,trace.outcome.seconds) or trace.outcome.seconds
        assert(table.concat(text,'|'):find(('Practice best: %.2f s'):format(best),1,true))
    end
    if trace.outcome.state~='finished' and not best then
        assert(table.concat(text,'|'):find('Gold target: 20.00 s',1,true))
    else
        assert(not table.concat(text,'|'):find('Gold target:',1,true))
    end
    local after=writes
    local terminal_bank=active.body_bank()
    for _=1,12 do tick(dt); paint() end
    assert(writes==after and active.body_bank()==terminal_bank)
    local miss = active.missed_gate()
    if trace.outcome.state=='missed_gate' then
        local offset = math.abs(miss.offset)-miss.half_width
        local distance = offset<0.01 and '<0.01 m' or ('%.2f m'):format(offset)
        local label = miss.index==5 and 'Finish' or ('Gate '..(miss.index-1))
        local expected_miss=('%s crossing: %s outside the %s edge (±2.05 m).'):format(
            label, distance, miss.offset>0 and 'north' or 'south')
        assert(table.concat(text,'|'):find(expected_miss,1,true))
        misses=misses+1
        press('r',true); assert(not active.missed_gate())
    else
        assert(not miss and not table.concat(text,'|'):find('outside the',1,true))
    end
end
assert(misses==1 and qualified==1 and writes==1)
print('GSA_MTA_PARK_GATE_MISS_READOUT_PASS')
press('backspace',true); before=blocked
press('w',true); assert(blocked==before)
text={}; paint(); assert(#text==0)
dofile(base..'/client/park_preview.lua') -- Same private files, new client-script state.
open()
text={}; listeners.onClientRender()
assert(table.concat(text,'|'):find(('Practice best: %.2f s'):format(best),1,true) and writes==1)
assert(not table.concat(text,'|'):find('Gold target:',1,true))
print('GSA_MTA_PARK_PREVIEW_PERSISTED_BEST_PASS')
dead=true; listeners.onClientPreRender(dt)
listeners.onClientKey('w',true); assert(blocked==before)
text={}; listeners.onClientRender(); assert(#text==0)
assert(bank_witnesses>0)
print('GSA_MTA_PARK_PREVIEW_BODY_BANK_DISPLAY_PASS 2')
print('GSA_MTA_PARK_PREVIEW_GOLD_TARGET_PASS 4')
print('GSA_MTA_PARK_PREVIEW_HEAD_DISPLAY_PASS')
print('GSA_MTA_PARK_CLIENT_PREVIEW_PASS 2')
