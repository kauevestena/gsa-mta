local r=assert(arg[1])
dofile(r..'/core/tunnel_pose.lua')
local car={x=8,y=10,z=2,dim=9,vx=0,vy=0,vz=0}
local p={x=8,y=10,z=2,dim=9,vehicle=car};car.driver=p
local o={x=8,y=10,z=2,dim=9,vehicle=car}
local now,timers,chat,events,fn=0,{}, {},{}
root={}
function isElement(x) return x==p or x==o or x==car end
function getElementType(x) return x==car and 'vehicle' or 'player' end
function isPedDead(x) return x.dead or false end
function getElementInterior(x) return x.interior or 0 end
function getElementDimension(x) return x.dim end
function getElementPosition(x) return x.x,x.y,x.z end
function getElementMatrix(x,legacy) assert(x==car and legacy==false);return car.matrix end
function getElementVelocity(x) return x.vx,x.vy,x.vz end
function getPedOccupiedVehicle(x) return x.vehicle end
function getVehicleOccupant(x,i) assert(i==0);return x.driver end
function getTickCount() return now end
function createBlip() return false end
function outputChatBox(s,player) assert(player==p or player==o);chat[#chat+1]={player,s} end
function addCommandHandler(n,f) assert(n=='gsatunnelwalk');fn=f end
function addEventHandler(n,at,f) assert(at==root);events[n]=f end
function setTimer(f,interval,count)
    assert(interval==50 and count==0)
    local t={active=true,f=f};timers[#timers+1]=t;return t
end
function isTimer(t) return t.active end
function killTimer(t) assert(t.active);t.active=false end
function getPlayerAccount() error('read account') end
function setAccountData() error('changed campaign') end
function triggerClientEvent() error('recorded event') end
dofile(r..'/server/tunnel_portal_walk.lua')
local function cmd(w,mode) fn(w,'gsatunnelwalk',mode) end
local function last(w,s) assert(chat[#chat][1]==w and chat[#chat][2]:find(s,1,true),chat[#chat][2]) end
local function tick(t,delta) assert(t.active);now=now+delta;t.f() end
cmd(p,'start');cmd(o,'start')
cmd(o,'park');last(o,'as the driver');assert(#timers==0)
car.x=10;cmd(p,'park');assert(#timers==0);car.x=8
car.vz=.001;cmd(p,'park');assert(#timers==0);car.vz=0
now=4294967246;cmd(p,'park');local t=timers[1]
cmd(p,'park');last(p,'already running');assert(#timers==1)
for i=1,39 do tick(t,50) end
assert(t.active);tick(t,50);assert(not t.active)
assert(chat[#chat-1][2]:find('No instrument update, scan or campaign credit',1,true))
last(p,'west done, east pending')
cmd(o,'status');last(o,'west pending, east pending')
cmd(p,'park');t=timers[2];tick(t,201);assert(not t.active);last(p,'interrupted')
cmd(p,'park');t=timers[3];car.x=8.12;tick(t,50);assert(not t.active);car.x=8
cmd(p,'park');t=timers[4];car.driver=o;tick(t,50);assert(not t.active);car.driver=p
car.x,p.x=132,132;cmd(p,'park');last(p,'as the driver');assert(#timers==4)
car.x,p.x=256,256;cmd(p,'park');t=timers[5]
tick(t,201);assert(not t.active)
cmd(p,'status');last(p,'west done, east pending')
cmd(p,'park');t=timers[6]
for i=1,40 do tick(t,50) end
assert(not t.active);last(p,'west done, east done')
cmd(p,'status');last(p,'west done, east done')
cmd(p,'start');cmd(p,'status');last(p,'west pending, east pending')
cmd(p,'park');t=timers[7];source=p;events.onPlayerQuit();source=nil
assert(not t.active)
cmd(p,'park');last(p,'No walk-through')
car.x,p.x=8,8;car.y,p.y=10,10;car.z,p.z=2,2
car.matrix={[2]={0,0,1}};cmd(p,'align');last(p,'point the vehicle')
car.matrix={[2]={0,1,0}};cmd(p,'align')
car.matrix={[2]={1,0,0}} -- steering later cannot rotate the laid-out course
car.y,p.y=134,134;cmd(p,'status')
assert(chat[#chat-2][2]:find('blue midpoint 0.000 m',1,true))
cmd(p,'park');last(p,'as the driver');assert(#timers==7)
car.y,p.y=258,258;car.x,p.x=10,10;cmd(p,'park');last(p,'as the driver');assert(#timers==7)
car.x,p.x=8,8;cmd(p,'park');t=timers[8]
for i=1,40 do tick(t,50) end
assert(not t.active);last(p,'west pending, east done')
cmd(o,'align');last(o,'As the driver')
-- The same north-facing practice uses server position/velocity, not
-- camera heading or estimated GNSS/DMI. Height is reported separately.
car.x,p.x,car.z,p.z=7,7,2.4,2.4;car.vx,car.vy,car.vz=.018,.06,.5
cmd(p,'guide')
assert(chat[#chat-1][2]:find('+248.0 m from west, +1.0 m sideways (left positive), +0.4 m',1,true))
last(p,'Ground speed 3.13 m/s; signed along-course speed +3.00 m/s')
car.vy=-.06;cmd(p,'guide');last(p,'signed along-course speed -3.00 m/s')
car.vx=0/0;cmd(p,'guide');last(p,'unavailable')
cmd(o,'guide');last(o,'Use guide from the driver seat')
print('GSA_MTA_TUNNEL_DRIVE_GUIDE_PASS')
print('GSA_MTA_TUNNEL_ALIGNED_PRACTICE_PASS')
print('GSA_MTA_TUNNEL_PARK_REHEARSAL_PASS')
print('GSA_MTA_TUNNEL_TWO_PORTAL_REHEARSAL_PASS')
