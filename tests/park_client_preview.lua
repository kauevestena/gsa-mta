local base, fixture_path = assert(arg[1]), assert(arg[2])
dofile(base..'/core/codec.lua')
dofile(base..'/core/park_sprint.lua')
dofile(base..'/core/park_preview_clock.lua')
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
for _,m in ipairs({'Closed-course diagram','CALDO DE CANA','CAFÉ DO PARQUE','OFICINA PEDAL','Backspace Close'}) do
    assert(shown:find(m,1,true),m)
end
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
for i, trace in ipairs(fixture.traces) do
    press('r',true)
    for _, control in ipairs(trace.inputs) do
        press('w',control[2]==1); press('s',control[2]==-1)
        press('space',control[3]==1); press('a',control[4]==1); press('d',control[4]==-1)
        for _=1,control[1] do tick(dt) end
    end
    text={}
    paint()
    local pitch,roll=active.head()
    local expected=('Last head sample (pitch / roll): %+.1f° / %+.1f°'):format(pitch,roll)
    assert(table.concat(text,'|'):find(expected,1,true))
    assert(active.score().state==trace.outcome.state)
    assert(math.abs(active.score().seconds-trace.outcome.seconds)<1e-9)
    assert(active.score().medal==trace.outcome.medal)
end
press('backspace',true); before=blocked
press('w',true); assert(blocked==before)
text={}; paint(); assert(#text==0)
open(); dead=true; tick(dt)
press('w',true); assert(blocked==before)
text={}; paint(); assert(#text==0)
print('GSA_MTA_PARK_PREVIEW_HEAD_DISPLAY_PASS')
print('GSA_MTA_PARK_CLIENT_PREVIEW_PASS 2')
