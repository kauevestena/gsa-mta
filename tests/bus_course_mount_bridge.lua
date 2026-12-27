local base=assert(arg[1])
resourceRoot={};root={};localPlayer={}
local events,calls={},{}
local running,present=true,true
local active
function addEvent(name,remote)assert(remote==true);events[name]={} end
function addEventHandler(name,target,handler,propagate)
    assert(target==resourceRoot and propagate==false)
    events[name]=events[name] or {};events[name].handler=handler
end
function getResourceFromName(name)assert(name=='gsa_bus_course');return present and {} or false end
function getResourceState(_)return running and 'running' or 'stopped' end
function isElement(token)return type(token)=='table' and not token.dead end
local kit={}
function kit:mountBusCourseCheck(c,p,w,d)
    calls[#calls+1]={'mount',c,p,w,d}
    if active then return false,'already_mounted' end
    active={};return true,active
end
function kit:unmountBusCourse(token)
    assert(token~=nil)
    calls[#calls+1]={'unmount',token}
    if active~=token then return false end
    token.dead=true;active=nil;return true
end
function kit:mountBusCourse()error('Unconditional legacy API is unsafe')end
exports={gsa_bus_course=kit}
dofile(base..'/client/bus_course_mount.lua')
local function fire(name,...)
    events[name].handler(...)
end
local c,p,w={1,2,3},{1,232,3},{231,2,3}
source=root;fire('gsa:busCourseMount',c,p,w,77);assert(#calls==0)
source=resourceRoot;present=false;fire('gsa:busCourseMount',c,p,w,77);assert(#calls==0)
present=true;running=false;fire('gsa:busCourseMount',c,p,w,77);assert(#calls==0)
running=true;fire('gsa:busCourseMount',c,p,w,77);assert(#calls==1 and calls[1][1]=='mount' and calls[1][5]==77)
local first=active;assert(isElement(first))
source=root;fire('gsa:busCourseUnmount');assert(#calls==1 and active==first)
source=resourceRoot;fire('gsa:busCourseMount',c,p,w,77);assert(#calls==1 and active==first)
fire('gsa:busCourseUnmount');assert(#calls==2 and calls[2][1]=='unmount' and calls[2][2]==first and first.dead and not active)
fire('onClientResourceStop');assert(#calls==2)
-- An independent diagnostic mount pre-exists: failed bridge request
-- cannot release it on unmount or shutdown.
active={};local foreign=active
fire('gsa:busCourseMount',c,p,w,77);assert(#calls==3 and active==foreign)
fire('gsa:busCourseUnmount');fire('onClientResourceStop');assert(#calls==3 and not foreign.dead)
foreign.dead=true;active=nil
-- A newer kit instance may have replaced the original element.
fire('gsa:busCourseMount',c,p,w,77);first=active
first.dead=true;active={};foreign=active
fire('gsa:busCourseUnmount');assert(#calls==4 and active==foreign and not foreign.dead)
foreign.dead=true;active=nil
-- Unsupported legacy kit fails closed, never mounting or unmounting anything.
local current=kit.mountBusCourseCheck;kit.mountBusCourseCheck=nil
fire('gsa:busCourseMount',c,p,w,77);fire('gsa:busCourseUnmount');assert(#calls==4 and not active)
kit.mountBusCourseCheck=current
fire('gsa:busCourseMount',c,p,w,77);first=active
fire('onClientResourceStop');assert(#calls==6 and calls[6][2]==first and first.dead and not active)
print('GSA_MTA_BUS_COURSE_CLIENT_BRIDGE_PASS 7')
print('GSA_MTA_BUS_COURSE_CLIENT_BRIDGE_OWNERSHIP_PASS 4')
