local resource=assert(arg[1])
local handlers,events,blips,timers,chat={},{},{},{},{}
root={};resourceRoot={}
local p={kind='player',x=100,y=200,z=10,dim=4,int=0,ground=true}
local q={kind='player',x=10,y=20,z=30,dim=7,int=0,ground=true}
local clock=4294967000
local fail_blip,fail_dim,fail_timer=false,false,false
function addCommandHandler(name,f) handlers[name]=f end
function addEventHandler(name,_,f) events[name]=f end
function isElement(e) return type(e)=='table' and e.kind and not e.deleted end
function getElementType(e) return e.kind end
function isPedDead(e) return e.dead end
function getPedOccupiedVehicle(e) return e.vehicle end
function isPedOnGround(e) return e.ground end
function getElementDimension(e) return e.dim end
function getElementInterior(e) return e.int end
function getElementPosition(e) return e.x,e.y,e.z end
function getTickCount() return clock%4294967296 end
function createBlip(x,y,z,_,_,_,_,_,_,_,_,visible)
    assert(visible==p or visible==q)
    if fail_blip then return false end
    local b={kind='blip',owner=visible,x=x,y=y,z=z};blips[#blips+1]=b;return b
end
function setElementDimension(e,dim) if fail_dim then return false end;e.dim=dim;return true end
function destroyElement(e) assert(not e.deleted);e.deleted=true end
function setTimer(f,ms,repeats)
    assert(ms==100 and repeats==0)
    if fail_timer then return false end
    local t={f=f};timers[#timers+1]=t;return t
end
function isTimer(t) return not t.dead end
function killTimer(t) assert(not t.dead);t.dead=true end
function outputChatBox(message,target) assert(target==p or target==q);chat[#chat+1]={message,target} end
function getPlayerAccount() error('No account access') end
function getAccountData() error('No save access') end
function setAccountData() error('No save writes') end
function givePlayerMoney() error('No reward') end
local function step(ms,n)
    for i=1,n or 1 do
        clock=clock+ms
        for _,t in ipairs(timers) do if not t.dead then t.f() end end
    end
end
local function event(n,e) source=e;events[n]();source=nil end
dofile(resource..'/server/landmark_walk.lua')
local cmd=assert(handlers.gsalandmarkwalk)
cmd(false,nil,'start','zero');assert(#blips==0)
p.int=1;cmd(p,nil,'start','zero');assert(#blips==0);p.int=0
p.vehicle={};cmd(p,nil,'start','zero');assert(#blips==0);p.vehicle=nil
local before=#chat
cmd(p,nil,'start','zero','en');cmd(q,nil,'start','clock','pt')
assert(#chat==before+4)
assert(chat[before+1][1]=='[GSA Landmark Practice] Original instruction (reference only) — Dona Clara: Hold position for five seconds over the brass cap to log the landmark in Geopedia.' and chat[before+1][2]==p)
assert(chat[before+2][1]:find('No campaign reward',1,true) and chat[before+2][2]==p)
assert(chat[before+3][1]=='[GSA Landmark Practice] Instrução original (apenas referência) — Dona Clara: Permaneça imóvel por cinco segundos sobre o pino para registrar o marco na Geopédia.' and chat[before+3][2]==q)
assert(chat[before+4][1]:find('Sem recompensa de campanha',1,true) and chat[before+4][2]==q)
print('GSA_MTA_ORIGINAL_LANDMARK_DISPATCH_PASS 2')
assert(blips[1].owner==p and blips[1].dim==4 and blips[2].owner==q and blips[2].dim==7)
q.x=15 -- outside 4m
p.x=104 -- inclusive horizontal boundary, height ignored
p.z=12
step(100,50) -- first qualifying sample starts zero -> 4.9s
assert(not blips[1].deleted and not blips[2].deleted)
step(100,1)
assert(blips[1].deleted and timers[1].dead and not blips[2].deleted)
assert(chat[#chat][1]:find('no Coords or history',1,true) and chat[#chat][2]==p)
q.x=10;step(100,20);event('onPlayerVehicleEnter',q);step(100,31)
assert(not blips[2].deleted)
step(500,1);step(100,49);assert(not blips[2].deleted);step(100,1)
assert(blips[2].deleted and chat[#chat][2]==q)
cmd(p,nil,'start','zero');local old=blips[#blips];local oldtimer=timers[#timers]
before=#chat;fail_blip=true;cmd(p,nil,'start','clock');fail_blip=false
assert(#chat==before+1 and not chat[#chat][1]:find('Original instruction',1,true))
assert(not old.deleted and not oldtimer.dead and blips[#blips]==old)
before=#chat;fail_dim=true;cmd(p,nil,'start','clock');fail_dim=false
assert(#chat==before+1 and not chat[#chat][1]:find('Original instruction',1,true))
assert(not old.deleted and not oldtimer.dead and blips[#blips].deleted)
before=#chat;fail_timer=true;cmd(p,nil,'start','clock');fail_timer=false
assert(#chat==before+1 and not chat[#chat][1]:find('Original instruction',1,true))
assert(not old.deleted and not oldtimer.dead and blips[#blips].deleted)
p.x=109;step(100,1);p.x=104;step(100,50);assert(not old.deleted)
p.x=108.01;step(100,1);p.x=104;step(100,50);assert(not old.deleted)
p.vehicle={};step(100,1);p.vehicle=nil;step(100,50);assert(not old.deleted)
cmd(p,nil,'status');assert(chat[#chat][1]:find('4.9 / 5 s',1,true))
event('onElementDimensionChange',p);assert(old.deleted and oldtimer.dead)
cmd(p,nil,'start','zero');local transient=blips[#blips]
step(120000,1);assert(transient.deleted and chat[#chat][1]:find('expired',1,true))
cmd(p,nil,'start','zero');cmd(q,nil,'start','clock','pt')
local a,b=blips[#blips-1],blips[#blips]
event('onPlayerWasted',p);assert(a.deleted and not b.deleted)
event('onPlayerQuit',q);assert(b.deleted)
cmd(p,nil,'start','zero');cmd(q,nil,'start','clock')
event('onResourceStop',resourceRoot)
for _,b in ipairs(blips) do assert(b.deleted) end
for _,t in ipairs(timers) do assert(t.dead) end
print('GSA_MTA_LANDMARK_WALK_PASS 4 5 2')
