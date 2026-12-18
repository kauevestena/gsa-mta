-- The native client still needs to confirm real model streaming and collisions.
local folder=assert(arg[1])
local function item(x,d)
    return {kind='player',x=x,y=2,z=3,rx=0,ry=0,rz=45,dimension=d,interior=0}
end
root,resourceRoot={},{}
local player,other,occupied=item(1,0),item(11,0),item(90,60000)
local players={player,other,occupied}
local event,commands,timers,ship={},{},{},{}
local fail_at
local vehicles,cancelled,ejected={},false,nil
local chat={}
local native_clock=4294966296
function getTickCount() return native_clock%4294967296 end
function isVehicleOnGround(v) return v.ground==true end
local function fire(name,element,actor,...)
    local previous_source,previous_actor=source,client
    source,client=element,actor
    event[name](...)
    source,client=previous_source,previous_actor
end
function addEvent() end
function addEventHandler(name,_,callback) event[name]=callback end
function addCommandHandler(name,callback,restricted)
    assert(name=='gsaharborpreview' and restricted==true)
    commands[name]=callback
end
function outputChatBox(message,target) chat[#chat+1]={message,target} end
function getVehicleOccupant(v,seat) if seat==0 then return v.driver end end
function getElementVelocity(v) return v.vx,v.vy,v.vz end
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function isPedDead(p) return p.dead==true end
function getPedOccupiedVehicle(p) return p.vehicle or p.driving==true end
function isElementFrozen(p) return p.frozen==true end
function getElementInterior(p) return p.interior end
function getElementDimension(p) return p.dimension end
function getElementsByType(kind)
    if kind=='player' then return players end
    if kind=='vehicle' then
        local live={}
        for _,v in ipairs(vehicles) do if isElement(v) then live[#live+1]=v end end
        return live
    end
    return {}
end
function createVehicle(model,x,y,z,rx,ry,rz)
    assert(model==482 and x==-2 and y==-2 and z==451 and rx==0 and ry==0 and rz==270)
    local v={kind='vehicle',dimension=0,interior=0,x=x,y=y,z=z}
    vehicles[#vehicles+1]=v
    return v
end
function destroyElement(v)
    fire('onElementDestroy',v,nil)
    v.kind=nil
end
function cancelEvent() cancelled=true end
function removePedFromVehicle(p) p.vehicle=nil;ejected=p end
function getElementPosition(p) return p.x,p.y,p.z end
function getElementRotation(p) return p.rx,p.ry,p.rz end
function setElementDimension(p,d)
    if p.kind=='vehicle' and fail_at=='vehicle dimension' then fail_at=nil;return false end
    p.dimension=d
    fire('onElementDimensionChange',p,nil)
    return true
end
function setElementPosition(p,x,y,z)
    if fail_at=='position' then fail_at=nil;return false end
    p.x,p.y,p.z=x,y,z
    return true
end
function setElementRotation(p,x,y,z) p.rx,p.ry,p.rz=x,y,z;return true end
function setElementFrozen(p,f) p.frozen=f;return true end
function setTimer(cb,ms,reps)
    local timer={cb=cb,ms=ms,reps=reps,active=true}
    timers[#timers+1]=timer
    return timer
end
function isTimer(t) return t.active end
function killTimer(t) t.active=false end
function triggerClientEvent(p,name,scope,id,d)
    assert(scope==resourceRoot)
    ship[#ship+1]={p,name,id,d}
    return true
end

dofile(folder..'/course.lua')
dofile(folder..'/server.lua')
local c=HarborPreview
local function command(p,mode) commands.gsaharborpreview(p,'gsaharborpreview',mode) end
local function restored(p,x)
    assert(p.dimension==0 and p.x==x and p.y==2 and p.z==3 and p.rz==45 and not p.frozen)
end
assert(#ship==0)
player.driving=true
command(player,'start');assert(#ship==0)
player.driving=false
fail_at='position'
command(player,'start');restored(player,1)
command(player,'start')
local m=ship[#ship]
assert(m[1]==player and m[2]==c.mount and m[4]==60001)
assert(player.frozen and player.dimension==60001 and player.x==-8 and player.z==451)
command(player,'drive');assert(#vehicles==0)
local expire=timers[#timers]
assert(expire.ms==12000)
fire(c.report,resourceRoot,other,m[3],true);assert(player.frozen)
fire(c.report,resourceRoot,player,m[3]-1,true);assert(player.frozen)
fire(c.report,player,player,m[3],true);assert(player.frozen)
fire(c.report,resourceRoot,player,m[3],true);assert(not player.frozen and not isTimer(expire))
player.x,player.y=-2,-2
command(player,'drive');assert(#vehicles==0)
player.x,player.y=-8,0
fail_at='vehicle dimension'
command(player,'drive');assert(#vehicles==1 and not isElement(vehicles[1]))
command(player,'drive')
local van=vehicles[2]
assert(van.dimension==60001 and isElement(van))
command(player,'guide');assert(chat[#chat][1]:match('driver seat'))
player.vehicle=van;van.driver=player
van.x,van.y,van.z=124,-1.5,450.7
van.vx,van.vy,van.vz=-0.06,0.08,0.40
command(player,'guide')
assert(chat[#chat-2][2]==player and chat[#chat-2][1]:find('+124.0 m from west, -1.5 m sideways',1,true))
assert(chat[#chat-1][1]:find('west -124.0 m | blue offload +0.0 m | east +124.0 m',1,true))
assert(chat[#chat][1]:find('Ground speed 5.00 m/s; eastward -3.00 m/s.',1,true))
assert(chat[#chat][1]:find('not a survey rule',1,true))
van.vx=0/0;command(player,'guide');assert(chat[#chat][1]:find('unavailable',1,true))
van.vx=0.06
van.dimension=60007;command(player,'guide');assert(chat[#chat][1]:match('driver seat'));van.dimension=60001
other.vehicle=van;command(other,'guide');assert(chat[#chat][2]==other and chat[#chat][1]:match('driver seat'));other.vehicle=nil
command(other,'probe');assert(chat[#chat][2]==other and chat[#chat][1]:match('driver seat'))
command(player,'probe');local watch=timers[#timers];assert(watch.ms==50 and watch.reps==0)
command(player,'probe');assert(timers[#timers]==watch and chat[#chat][1]:match('already running'))
for i=1,40 do
    native_clock=native_clock+50
    van.ground=i%4~=0
    watch.cb()
end
assert(not isTimer(watch) and chat[#chat-1][1]:find('30/40 callbacks over 2.00 s; largest sample gap 50 ms',1,true))
assert(chat[#chat][1]:find('No continuous contact, survey stop, or scan was measured.',1,true))
assert(ship[#ship][1]==player and ship[#ship][2]==c.deck_probe and ship[#ship][3]==m[3] and ship[#ship][4]==van)
command(player,'probe');watch=timers[#timers]
native_clock=native_clock+225;watch.cb()
assert(not isTimer(watch) and chat[#chat][1]:find('interrupted',1,true))
command(player,'probe');watch=timers[#timers]
player.vehicle=nil;native_clock=native_clock+50;watch.cb()
assert(not isTimer(watch))
player.vehicle=van
command(other,'park')
assert(chat[#chat][2]==other and chat[#chat][1]:match('driver seat'))
van.ground=true
van.vx,van.vy,van.vz=0,0,0
van.x,van.y,van.z=124,0,450
local count=#timers
command(player,'park')
assert(#timers==count and chat[#chat][1]:find('Blue is not a stop.',1,true))
van.x,van.z=0,452
command(player,'park')
assert(#timers==count)
van.z=450
command(player,'park');local park=timers[#timers]
command(player,'probe');assert(timers[#timers]==park and chat[#chat][1]:match('already running'))
native_clock=native_clock+50;van.vz=0.002;park.cb()
assert(not isTimer(park) and chat[#chat][1]:find('No stop was counted.',1,true))
van.vz=0
command(player,'park');park=timers[#timers]
native_clock=native_clock+201;park.cb()
assert(not isTimer(park))
command(player,'park');park=timers[#timers]
for i=1,39 do native_clock=native_clock+50;park.cb() end
assert(isTimer(park))
native_clock=native_clock+50;park.cb()
assert(not isTimer(park) and chat[#chat][1]:find('west done, east pending',1,true))
van.x=248
command(player,'park');park=timers[#timers]
for i=1,40 do native_clock=native_clock+50;park.cb() end
assert(not isTimer(park) and chat[#chat][1]:find('west done, east done',1,true))
assert(chat[#chat][1]:find('No survey stop, scan or campaign credit.',1,true))
print('GSA_MTA_HARBOR_PREVIEW_PARK_REHEARSAL_PASS')
command(player,'probe');local active_probe=timers[#timers]
print('GSA_MTA_HARBOR_PREVIEW_GROUND_DIAGNOSTIC_PASS')
print('GSA_MTA_HARBOR_PREVIEW_GUIDE_PASS')

command(player,'drive');assert(#vehicles==2)
fire('onVehicleStartEnter',van,nil,other,0);assert(cancelled)
cancelled=false
fire('onVehicleStartEnter',van,nil,player,1);assert(cancelled)
cancelled=false
fire('onVehicleStartEnter',van,nil,player,0);assert(not cancelled)
fire('onVehicleEnter',van,nil,other,0);assert(ejected==other)
ejected=nil
fire('onVehicleEnter',van,nil,player,0);assert(ejected==nil)
command(other,'start')
assert(other.dimension==60002)
local second=ship[#ship]
fire(c.report,resourceRoot,other,second[3],false)
restored(other,11)
player.vehicle=van
command(player,'stop');restored(player,1);assert(not isElement(van) and ejected==player and not player.vehicle and not isTimer(active_probe))
command(player,'start');timers[#timers].cb();restored(player,1)
command(player,'start')
setElementDimension(player,64)
assert(player.dimension==64 and player.x==-8 and not player.frozen)
setElementDimension(player,0);setElementPosition(player,1,2,3);setElementRotation(player,0,0,45)
command(player,'start')
fire('onResourceStop',resourceRoot,nil);restored(player,1)
command(player,'start')
fire(c.report,resourceRoot,player,ship[#ship][3],true)
command(player,'drive')
local leaving=vehicles[#vehicles]
assert(isElement(leaving))
setElementDimension(player,64)
assert(not isElement(leaving) and player.dimension==64)
print('GSA_MTA_HARBOR_PREVIEW_SERVER_PASS')
print('GSA_MTA_HARBOR_PREVIEW_DRIVE_PASS')

-- Same files, now a mock client: the three structural surfaces must all
-- be hit by this specific object before the preview can report readiness.
event={}
localPlayer=item(1,60001)
local report={}
local object={kind='object'}
local mounted,hit_mode,wrong_object=false,'floor_only',false
exports={gsa_harbor_tunnel={
    mountHarborTunnel=function(_,x,y,z,ex,ey,d)
        assert(x==0 and y==0 and z==450 and ex==1 and ey==0 and d==60001)
        mounted=true
        return object
    end,
    unmountHarborTunnel=function() mounted=false end,
}}
function isElementStreamedIn(el) return el==object and mounted end
function processLineOfSight(ax,ay,az,bx,by,bz,buildings,vehicles,peds,objects,dummies)
    assert(not buildings and not vehicles and not peds and objects and not dummies)
    if ax==42 then
        assert(bx==42 and by==ay and math.abs(bz-448.2)<1e-9)
        return true,42,0,449.575,wrong_object and other or object
    end
    if ax==-8 then return true,0,0,449.575,wrong_object and other or object end
    if hit_mode~='all' then return false end
    if bx==26 and by==ay then return true,26,0,455.60,object end
    return true,26,-5.3,451,object
end
function triggerServerEvent(name,scope,id,ready)
    assert(name==c.report and scope==resourceRoot)
    report[#report+1]={id,ready}
end
dofile(folder..'/client.lua')
fire(c.mount,resourceRoot,nil,12,60001)
local step=timers[#timers]
step.cb();assert(#report==0 and mounted)
hit_mode='all';wrong_object=true
step.cb();assert(#report==0)
wrong_object=false
step.cb();assert(report[1][1]==12 and report[1][2]==true and not isTimer(step))
local clientvan={kind='vehicle',dimension=60001,interior=0,x=42,y=0,z=451.2,driver=localPlayer}
localPlayer.vehicle=clientvan
function isVehicleWheelOnGround(v,i) assert(v==clientvan);return i~=3 end
local local_chat={}
function outputChatBox(message,r,g,b) assert(r==220 and g==195 and b==125);local_chat[#local_chat+1]=message end
fire(c.deck_probe,resourceRoot,nil,11,clientvan);assert(#local_chat==0)
fire(c.deck_probe,player,nil,12,clientvan);assert(#local_chat==0)
clientvan.driver=other
fire(c.deck_probe,resourceRoot,nil,12,clientvan);assert(#local_chat==0)
clientvan.driver=localPlayer
fire(c.deck_probe,resourceRoot,nil,12,clientvan)
assert(local_chat[1]:find('expected deck below van center; 3/4 wheels',1,true))
wrong_object=true
fire(c.deck_probe,resourceRoot,nil,12,clientvan)
assert(local_chat[2]:find('expected deck not confirmed below van center',1,true))
isVehicleWheelOnGround=nil
fire(c.deck_probe,resourceRoot,nil,12,clientvan)
assert(local_chat[3]:find('wheel contact API unavailable',1,true) and #report==1)
wrong_object=false
print('GSA_MTA_HARBOR_PREVIEW_DECK_WITNESS_PASS')
fire(c.dismiss,resourceRoot,nil,11);assert(mounted)
fire(c.dismiss,resourceRoot,nil,12);assert(not mounted)
hit_mode='floor_only'
fire(c.mount,resourceRoot,nil,13,60001)
step=timers[#timers]
for _=1,32 do step.cb() end
assert(report[2][1]==13 and report[2][2]==false and not mounted and not isTimer(step))
print('GSA_MTA_HARBOR_PREVIEW_CLIENT_PASS')
