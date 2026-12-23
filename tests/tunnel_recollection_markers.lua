local resource=assert(arg[1])
for _,name in ipairs({'tunnel_custody','tunnel_coverage','tunnel_vertical','tunnel_office','tunnel_pose','tunnel_recollection_practice'}) do
    dofile(resource..'/core/'..name..'.lua')
end
local p,o={x=8,y=10,z=2,dim=9},{x=20,y=30,z=1,dim=4}
local target,handler,msg,added,removed,events=nil,nil,{}, {}, {}, {}
local fail_dimension=false
root={}
function isElement(x) return x==p or x==o or type(x)=='table' and x.active==true end
function getElementType(x) return (x==p or x==o) and 'player' or 'blip' end
function getPedOccupiedVehicle(player) return player.vehicle end
function getVehicleOccupant(vehicle,seat) assert(seat==0);return vehicle.driver end
function getElementMatrix(vehicle,legacy) assert(legacy==false);return vehicle.matrix end
function isPedDead(x) return x.dead or false end
function getElementInterior(x) return x.interior or 0 end
function getElementDimension(x) return x.dim end
function getElementPosition(x) return x.x,x.y,x.z end
function createBlip(x,y,z,icon,size,r,g,b,a,order,range,recipient)
    assert(recipient==target and a==255)
    local t={x=x,y=y,z=z,active=true,owner=recipient,r=r,g=g,b=b}
    added[#added+1]=t;return t
end
function setElementDimension(x,d) x.dim=d;return not fail_dimension end
function destroyElement(x) assert(x.active);x.active=false;removed[#removed+1]=x end
function outputChatBox(s,player) assert(player==target and #s<200);msg[#msg+1]=s end
function addCommandHandler(n,f) assert(n=='gsatunnelwalk' and not handler);handler=f end
function addEventHandler(n,at,f) assert(at==root);events[n]=f end
function getPlayerAccount() error('read account') end
function setAccountData() error('changed account') end
function triggerClientEvent() error('broadcast') end
dofile(resource..'/server/tunnel_portal_walk.lua')
local function run(who,n,...)
    msg,target={},who
    handler(who,'gsatunnelwalk',...)
    assert(#msg==n,table.concat(msg,'; '))
end
local function has(i,s) assert(msg[i]:find(s,1,true),msg[i]) end
local function near(a,b) return math.abs(a-b)<1e-8 end
run(false,0,'recollect','west-gap')
run(p,1,'recollect','west-gap')
run(p,2,'start')
run(p,2,'recollect','west-gap');has(1,'0–20 m, 20–40 m');has(1,'approach adds 24 m')
local a,b=added[4],added[5]
assert(a.x==8+34 and b.x==8+54 and a.y==10 and a.r==190 and a.b==230 and a.dim==9)
assert(added[1].active and added[2].active and added[3].active)
run(o,1,'recollect','east-gap');assert(a.active and b.active)
fail_dimension=true
run(p,1,'recollect','east-gap');has(1,'previous practice marks kept');assert(a.active and b.active and not added[6].active)
fail_dimension=false
run(p,2,'recollect','east-gap');has(1,'160–180 m, 180–200 m');assert(not a.active and not b.active)
local c,d=added[7],added[8]
assert(c.x==8+194 and d.x==8+214 and c.owner==p and d.owner==p)
run(p,1,'recollect','repeat-west');has(1,'no road gaps');has(1,'east portal mark');assert(not c.active and not d.active)
assert(added[1].active and added[2].active and added[3].active)
local car={active=true,x=120,y=-40,z=4,dim=4,driver=o,matrix={[2]={.3,.4,.5}}}
o.vehicle=car;o.x,o.y,o.z=120,-40,4
local before=#added
run(o,2,'align')
run(o,2,'recollect','east-gap')
local e,f=added[before+4],added[before+5]
assert(near(e.x,120+.6*194) and near(e.y,-40+.8*194) and e.z==4 and e.dim==4)
assert(near(f.x,120+.6*214) and near(f.y,-40+.8*214))
run(o,1,'recollect','clear');assert(not e.active and not f.active and added[before+1].active)
run(o,2,'recollect','west-gap')
local k,l=added[#added-1],added[#added]
source=o;events.onElementDimensionChange();source=nil
assert(not k.active and not l.active and added[1].active)
run(p,1,'stop');assert(not added[1].active and not added[2].active and not added[3].active)
print('GSA_MTA_TUNNEL_RECOLLECTION_MARKER_PASS 2 2')
