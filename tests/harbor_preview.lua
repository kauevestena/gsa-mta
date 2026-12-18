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
function outputChatBox() end
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function isPedDead(p) return p.dead==true end
function getPedOccupiedVehicle(p) return p.driving==true end
function isElementFrozen(p) return p.frozen==true end
function getElementInterior(p) return p.interior end
function getElementDimension(p) return p.dimension end
function getElementsByType(kind) return kind=='player' and players or {} end
function getElementPosition(p) return p.x,p.y,p.z end
function getElementRotation(p) return p.rx,p.ry,p.rz end
function setElementDimension(p,d)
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
local expire=timers[#timers]
assert(expire.ms==12000)
fire(c.report,resourceRoot,other,m[3],true);assert(player.frozen)
fire(c.report,resourceRoot,player,m[3]-1,true);assert(player.frozen)
fire(c.report,player,player,m[3],true);assert(player.frozen)
fire(c.report,resourceRoot,player,m[3],true);assert(not player.frozen and not isTimer(expire))
command(other,'start')
assert(other.dimension==60002)
local second=ship[#ship]
fire(c.report,resourceRoot,other,second[3],false)
restored(other,11)
command(player,'stop');restored(player,1)
command(player,'start');timers[#timers].cb();restored(player,1)
command(player,'start')
setElementDimension(player,64)
assert(player.dimension==64 and player.x==-8 and not player.frozen)
setElementDimension(player,0);setElementPosition(player,1,2,3);setElementRotation(player,0,0,45)
command(player,'start')
fire('onResourceStop',resourceRoot,nil);restored(player,1)
print('GSA_MTA_HARBOR_PREVIEW_SERVER_PASS')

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
fire(c.dismiss,resourceRoot,nil,11);assert(mounted)
fire(c.dismiss,resourceRoot,nil,12);assert(not mounted)
hit_mode='floor_only'
fire(c.mount,resourceRoot,nil,13,60001)
step=timers[#timers]
for _=1,32 do step.cb() end
assert(report[2][1]==13 and report[2][2]==false and not mounted and not isTimer(step))
print('GSA_MTA_HARBOR_PREVIEW_CLIENT_PASS')
