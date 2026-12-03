-- MTA API doubles: exercise event ownership, throttle, private snapshots and lifecycle.
local resource=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','facades'}) do dofile(resource..'/core/'..p..'.lua') end
local handlers,commands,snapshots={}, {}, {}
root={};resourceRoot={}
local a,b={player=true,x=0,y=0,z=0},{player=true,x=50,y=50,z=0}
local clock=1000
function addCommandHandler(name,fn) commands[name]=fn end
function addEvent() end
function addEventHandler(name,element,fn) handlers[name]=fn end
function isElement(p) return type(p)=='table' and p.player==true end
function getElementType() return 'player' end
function getPlayerAccount(p) return p.account end
function isGuestAccount() return false end
function getAccountData() return false end
function setAccountData() return true end
function getPedOccupiedVehicle() return false end
function getElementVelocity() return 0,0,0 end
function setTimer(fn) timer=fn end
function getElementPosition(p) return p.x,p.y,p.z end
function getElementDimension() return 0 end
function getElementInterior() return 0 end
function getTickCount() return clock end
function outputChatBox() end
function triggerClientEvent(p,name,element,view)
    assert(name=='gsa:surveySnapshot' and element==resourceRoot)
    snapshots[#snapshots+1]={p=p,view=view}
end
dofile(resource..'/server/facades.lua')
local function event(p,src,action)
    client=p;source=src;handlers['gsa:surveyAction'](action);client=nil;source=nil
end
event(a,b,'start');assert(#snapshots==0)
event(nil,resourceRoot,'start');assert(#snapshots==0)
event(a,resourceRoot,{});assert(#snapshots==0)
event(a,resourceRoot,'bogus');assert(#snapshots==0)
event(a,resourceRoot,'start')
assert(#snapshots==1 and snapshots[1].p==a and snapshots[1].view.active)
assert(#snapshots[1].view.targets==3 and snapshots[1].view.targets[1].x==-3)
assert(snapshots[1].view.observations==nil and snapshots[1].view.account==nil)
event(a,resourceRoot,'capture');assert(#snapshots==1)
clock=clock+500;commands.gsacapture(a)
assert(snapshots[#snapshots].view.total==3)
a.x=4;clock=clock+500;event(a,resourceRoot,'capture')
assert(snapshots[#snapshots].view.reconstructed==3)
assert(snapshots[#snapshots].view.coverage_required and snapshots[#snapshots].view.coverage==1)
event(b,resourceRoot,'sync')
assert(snapshots[#snapshots].p==b and not snapshots[#snapshots].view.active)
clock=clock+500;event(a,resourceRoot,'deliver')
assert(not snapshots[#snapshots].view.settled)
source=a;handlers.onPlayerLogin();source=nil
assert(snapshots[#snapshots].p==a and not snapshots[#snapshots].view.active)
print('PASS HUD boundary: private state, spoof rejection, action whitelist, shared throttle, progress, guest settlement and reset')
