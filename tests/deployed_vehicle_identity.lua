-- Separate server API double: exact actor/account/deployment identity,
-- including the reentrant ordinary destroy callback and failed recall.
local root_path=assert(arg[1])
local commands,events,created={},{},{}
root,resourceRoot={},{}
local owner,other={},{ }
local p={kind='player',account=owner,dimension=0}
local peer={kind='player',account=owner,dimension=0}
local function live(kind)return {kind=kind}end
GSA={story_shop={inspect=function(actor,platform)
    if not actor or actor.kind~='player' or actor.account.guest then return nil end
    return {owned=true},actor.account
end}}
function isElement(e)return type(e)=='table' and not e.removed end
function getElementType(e)return e.kind end
local mutate_account
function getPlayerAccount(actor)
    if mutate_account then
        local previous=actor.account
        actor.account=other
        mutate_account=false
        return previous
    end
    return actor.account
end
function isGuestAccount(account)return account.guest==true end
function getElementInterior()return 0 end
function getPedOccupiedVehicle()return nil end
function isPedDead(actor)return actor.dead==true end
function isPedOnGround()return true end
function getElementPosition()return 1,2,3 end
function getElementDimension(actor)return actor.dimension end
function setElementDimension(v,d)v.dimension=d;return true end
function addCommandHandler(name,callback)commands[name]=callback end
function addEventHandler(name,target,callback)events[target]=events[target] or {};events[target][name]=callback;return true end
function outputChatBox()end
function getVehicleOccupant(v,index)if index==0 then return v.driver end end
function createVehicle(model,x,y,z)
    local v={kind='vehicle',model=model,x=x,y=y,z=z};created[#created+1]=v;return v
end
local destroy_probe,failed_vehicle
function destroyElement(v)
    if destroy_probe then destroy_probe(v) end
    if v==failed_vehicle then return false end
    v.removed=true;return true
end
function cancelEvent()end
dofile(root_path..'/server/story_vehicles.lua')
local V=GSA.story_vehicles
local function identity(actor,platform,vehicle)return V.isDeployedVehicle(actor,platform,vehicle) end
assert(not identity(p,'car',live('vehicle')) and not identity(p,'car',nil))
commands.gsastorycar(p)
local car=created[1]
assert(identity(p,'car',car) and not V.riddenBy(p,'car'))
car.driver=p
assert(V.riddenBy(p,'car')==car and identity(p,'car',car))
car.driver=nil;p.dead=true
assert(identity(p,'car',car) and not V.riddenBy(p,'car')) -- ejection or death alone doesn't establish loss
p.dead=false
assert(not identity(peer,'car',car) and not identity(p,'bicycle',car))
local foreign=live('vehicle');foreign.model=car.model
assert(not identity(p,'car',foreign))
p.account=other;assert(not identity(p,'car',car));p.account=owner
mutate_account=true;assert(not identity(p,'car',car));p.account=owner
assert(not identity({},'car',car) and not identity(p,'car',live('player')))
-- Routine recall emits a destroy callback while the element is still live.
destroy_probe=function(v)
    if v==car then
        v.driver=p -- callback could still see an occupant before native teardown
        assert(isElement(v) and not identity(p,'car',v) and not V.riddenBy(p,'car'))
        v.driver=nil
    end
end
failed_vehicle=car;commands.gsastorycar(p)
assert(identity(p,'car',car) and isElement(car) and created[2].removed) -- failed recall restores old lease
failed_vehicle=nil;commands.gsastorycar(p)
local replacement=created[3]
assert(car.removed and not identity(p,'car',car) and identity(p,'car',replacement))
destroy_probe=function(v)assert(v==replacement and not identity(p,'car',v))end
source=p;events[root].onPlayerLogout();source=nil
assert(replacement.removed and not identity(p,'car',replacement))
destroy_probe=nil;commands.gsastorybike(p)
local bike=created[4];assert(identity(p,'bicycle',bike) and not identity(p,'car',bike))
bike.removed=true;assert(not identity(p,'bicycle',bike))
print('GSA_MTA_DEPLOYED_VEHICLE_IDENTITY_PASS 15')
