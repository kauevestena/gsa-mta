local root_path=assert(arg[1])
local owner,other={},{}
local player={kind='player',account=owner,dimension=0}
local peer={kind='player',account=owner}
local commands,events,timers,created={},{},{},{}
root,resourceRoot={},{}
GSA={story_shop={inspect=function(p,platform)return {owned=true},p.account end}}
function isElement(e)return type(e)=='table' and not e.removed end
function getElementType(e)return e.kind end
function getPlayerAccount(p)return p.account end
function isGuestAccount(a)return a.guest==true end
function getElementInterior()return 0 end
function isPedDead(p)return p.dead==true end
function isPedOnGround()return true end
function getPedOccupiedVehicle()return nil end
function getElementPosition()return 1,2,3 end
function getElementDimension(e)return e.dimension end
function setElementDimension(e,d)e.dimension=d;return true end
function getVehicleOccupant(e,index)return index==0 and e.driver or nil end
local fail_hook
local after_create
function addEventHandler(name,target,fn)
    if name==fail_hook then return false end
    events[target]=events[target] or {};events[target][name]=fn;return true
end
function addCommandHandler(name,fn)commands[name]=fn end
function outputChatBox()end
function cancelEvent()end
function createVehicle(model,x,y,z)
    local v={kind='vehicle',model=model,x=x,y=y,z=z,blown=false}
    created[#created+1]=v;if after_create then after_create(v) end;return v
end
function destroyElement(v)v.removed=true;return true end
local fail_timer
function setTimer(fn,delay,count)
    assert(delay==50 and count==1)
    if fail_timer then return false end
    local timer={fn=fn,active=true};timers[#timers+1]=timer;return timer
end
function isTimer(t)return t.active end
function killTimer(t)t.active=false;return true end
function isVehicleBlown(v)return v.blown==true end
local function event(v,name,who)
    source=v;events[v][name](true,who);source=nil
end
local function fire(t,force)
    if t.active or force then t.active=false;t.fn() end
end
dofile(root_path..'/server/story_vehicles.lua')
local V=GSA.story_vehicles
local function loss(v)return V.isConfirmedVehicleLoss(player,'car',v)end
commands.gsastorycar(player)
local car=created[1]
assert(V.isDeployedVehicle(player,'car',car) and not loss(car))
player.dead=true;assert(not loss(car));player.dead=false
car.blown=true;assert(not loss(car));car.blown=false
-- A notification alone is insufficient; a canceled event never certifies.
event(car,'onVehicleExplode',peer)
assert(#timers==1 and not loss(car));fire(timers[1]);assert(not loss(car))
-- Repeated native signals before the deferred check coalesce.
event(car,'onVehicleExplode',peer);event(car,'onVehicleExplode',player)
assert(#timers==2 and not loss(car))
car.blown=true;assert(not loss(car));fire(timers[2]);assert(loss(car) and select(2,loss(car))==1)
assert(not V.isConfirmedVehicleLoss(peer,'car',car) and not V.isConfirmedVehicleLoss(player,'scooter',car))
event(car,'onVehicleExplode',peer);assert(#timers==2 and loss(car))
-- Respawn resets a confirmed witness and prevents stale timer resurrection.
car.blown=false;event(car,'onVehicleRespawn',peer);assert(not loss(car))
event(car,'onVehicleExplode',peer);car.blown=true;fire(timers[#timers])
assert(loss(car) and select(2,loss(car))==2)
car.blown=false;event(car,'onVehicleRespawn',peer)
event(car,'onVehicleExplode',peer);local stale=timers[#timers]
event(car,'onVehicleRespawn',peer);car.blown=true;fire(stale,true);assert(not loss(car))
car.blown=false
-- Changing account between native event and timer fails closed.
event(car,'onVehicleExplode',peer);car.blown=true;player.account=other;fire(timers[#timers])
player.account=owner;assert(not loss(car));car.blown=false
-- Failed timer scheduling cannot produce a witness.
fail_timer=true;event(car,'onVehicleExplode',peer);car.blown=true;assert(not loss(car));fail_timer=false;car.blown=false
-- A pending event on old element does not authorize a newly deployed car.
event(car,'onVehicleExplode',peer);local retired=timers[#timers]
commands.gsastorycar(player);local newer=created[2];car.blown=true;fire(retired,true)
assert(car.removed and not loss(car) and not loss(newer))
event(newer,'onVehicleExplode',peer);newer.blown=true
source=player;events[root].onPlayerLogout();source=nil
fire(timers[#timers],true);assert(not loss(newer))
fail_hook='onVehicleRespawn';commands.gsastorycar(player);local partial=created[3]
assert(V.isDeployedVehicle(player,'car',partial));partial.blown=true
event(partial,'onVehicleExplode',peer);assert(#timers==7 and not loss(partial))
print('GSA_MTA_CONFIRMED_VEHICLE_LOSS_PASS 16')
-- Voluntary replacement may not invalidate a private car field lease;
-- check again after native vehicle creation before retiring the old car.
fail_hook=nil
local blocked=true
GSA.bus_field_host={can_voluntarily_retire=function(v)return v~=partial or not blocked end}
commands.gsastorycar(player)
assert(#created==3 and not partial.removed and V.isDeployedVehicle(player,'car',partial))
commands.gsastorybike(player)
assert(#created==3 and V.isDeployedVehicle(player,'car',partial))
blocked=false;after_create=function()blocked=true end
commands.gsastorycar(player)
assert(#created==4 and created[4].removed and not partial.removed and V.isDeployedVehicle(player,'car',partial))
after_create=nil;blocked=false
commands.gsastorycar(player)
assert(#created==5 and partial.removed and V.isDeployedVehicle(player,'car',created[5]))
print('GSA_MTA_VOLUNTARY_FIELD_RETIRE_PASS 4')
