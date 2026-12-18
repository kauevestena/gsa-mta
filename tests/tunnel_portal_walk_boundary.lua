local resource=assert(arg[1])
dofile(resource..'/core/tunnel_pose.lua')
local p,o={x=8,y=10,z=2,dim=9},{x=0,y=0,z=1,dim=4}
local target,handler,msg,added,removed,events=nil,nil,{}, {}, {}, {}
local fail_dimension=false
root={}
function isElement(x) return x==p or x==o or type(x)=='table' and x.active==true end
function getElementType(x) return (x==p or x==o) and 'player' or 'blip' end
function getPedOccupiedVehicle() return nil end
function isPedDead(x) return x.dead or false end
function getElementInterior(x) return x.interior or 0 end
function getElementDimension(x) return x.dim end
function getElementPosition(x) return x.x,x.y,x.z end
function createBlip(x,y,z,icon,size,r,g,b,a,order,range,recipient)
    assert(recipient==target and a==255 and (r==230 and g==159 and b==55 or r==85 and g==181 and b==221))
    local t={x=x,y=y,z=z,active=true,owner=recipient,r=r,g=g,b=b}
    added[#added+1]=t;return t
end
function setElementDimension(x,d) x.dim=d; return not fail_dimension end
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
    assert(#msg==n)
end
local function has(i,s) assert(msg[i]:find(s,1,true),msg[i]) end
run(false,0,'start');run(p,1,'start','extra');run(o,1,'status');assert(#added==0)
run(p,2,'start');has(1,'248 m');has(2,'Private radar');has(2,'Nothing is uploaded.')
assert(added[1].x==8 and added[2].x==256 and added[2].z==2 and added[2].dim==9)
assert(added[1].r==230 and added[2].r==230 and added[3].r==85 and added[3].b==221
    and added[3].x==132 and added[3].z==2 and added[3].dim==9)
run(p,3,'status');has(2,'west portal area');has(2,'no stop or survey');has(3,'west pending, east pending')
p.x=10;run(p,3,'status');has(1,'west 2.000 m');has(2,'Outside both')
p.x=132;run(p,3,'status');has(1,'blue midpoint 0.000 m');has(2,'Outside both')
run(p,1,'park');has(1,'Park as the driver')
p.x=256;p.z=4;run(p,3,'status');has(2,'Outside both')
p.z=3.99;run(p,3,'status');has(2,'east portal area')
run(o,1,'status');has(1,'No walk-through')
source=p;events.onElementDimensionChange();source=nil
assert(#removed==3)
run(p,1,'status');has(1,'No walk-through')
fail_dimension=true;run(o,2,'start');has(2,'Radar unavailable');assert(#removed==4)
run(o,3,'status');has(2,'west portal area');run(o,1,'stop')
run(o,1,'status');has(1,'No walk-through')
print('GSA_MTA_TUNNEL_PORTAL_WALK_PASS')
print('GSA_MTA_TUNNEL_BLUE_OFFLOAD_MARKER_PASS')
