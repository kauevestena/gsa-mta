local base=assert(arg[1])
resourceRoot={};root={};localPlayer={}
local events,calls={},{}
local running,present=true,true
function addEvent(name,remote)assert(remote==true);events[name]={} end
function addEventHandler(name,target,handler,propagate)
    assert(target==resourceRoot and propagate==false)
    events[name]=events[name] or {};events[name].handler=handler
end
function getResourceFromName(name)assert(name=='gsa_bus_course');return present and {} or false end
function getResourceState(_)return running and 'running' or 'stopped' end
exports={gsa_bus_course={mountBusCourse=function(_,c,p,w,d)calls[#calls+1]={'mount',c,p,w,d}end,
    unmountBusCourse=function()calls[#calls+1]={'unmount'}end}}
dofile(base..'/client/bus_course_mount.lua')
local function fire(name,...)
    events[name].handler(...)
end
local c,p,w={1,2,3},{1,232,3},{231,2,3}
source=root;fire('gsa:busCourseMount',c,p,w,77);assert(#calls==0)
source=resourceRoot;present=false;fire('gsa:busCourseMount',c,p,w,77);assert(#calls==0)
present=true;running=false;fire('gsa:busCourseMount',c,p,w,77);assert(#calls==0)
running=true;fire('gsa:busCourseMount',c,p,w,77);assert(#calls==1 and calls[1][1]=='mount' and calls[1][5]==77)
source=root;fire('gsa:busCourseUnmount');assert(#calls==1)
source=resourceRoot;fire('gsa:busCourseUnmount');assert(#calls==2 and calls[2][1]=='unmount')
fire('onClientResourceStop');assert(#calls==3)
print('GSA_MTA_BUS_COURSE_CLIENT_BRIDGE_PASS 7')
