-- API doubles exercise optional console ownership and six real check IDs.
local path=assert(arg[1])
local commands,events,notes,calls={},{},{},{}
localPlayer,resourceRoot={},{}
local dimension,interior,state=71,0,'running'
local active
function getResourceFromName(n) assert(n=='gsa_bus_course');return n end
function getResourceState(n) assert(n=='gsa_bus_course');return state end
function isElement(v) return type(v)=='table' and not v.dead end
function getElementDimension(p)assert(p==localPlayer);return dimension end
function getElementInterior(p)assert(p==localPlayer);return interior end
function outputChatBox(s)notes[#notes+1]=s end
function addCommandHandler(n,f)assert(n=='gsabuscoursecheck');commands[n]=f end
function addEventHandler(n,e,f)events[n]=f end
function triggerServerEvent()error('No client evidence to server')end
function setElementPosition()error('No relocation')end
local kit={}
exports={gsa_bus_course=kit}
function kit:mountBusCourseCheck(c,p,w,d)
    calls[#calls+1]='mount'
    assert(c[1]==10 and p[2]==250 and w[1]==240 and d==71)
    if active then return false,'already_mounted' end
    active={};return true,active
end
function kit:unmountBusCourse(token)
    assert(token~=nil)
    calls[#calls+1]='unmount'
    if token~=active then return false end
    token.dead=true;active=nil;return true
end
function kit:inspectBusCourse(id,token)
    assert(token==active)
    calls[#calls+1]=id
    return {stop_id=id,deck_up_m=.003,stop_near_face_offset_m=5.62}
end
function kit:inspectBusCourseJoin(token)
    assert(token==active)
    return {{id='corner',deck_up_m=0},{id='port_side',deck_up_m=.004},
        {id='join',deck_up_m=0},{id='waterfront_side',deck_up_m=-.006}}
end
function kit:inspectBusCourseLane(token)
    assert(token==active)
    return {source='local_driver_position_not_capture',reference_enu_m={500902.249,7401050,101},in_lane=true}
end
dofile(path..'/placement.lua')
dofile(path..'/client.lua')
assert(#calls==0)
local cmd=assert(commands.gsabuscoursecheck)
local function run(action,extra)
    cmd('gsabuscoursecheck',action,extra)
    return notes[#notes]
end
assert(run('mount'):find('configure',1,true) and #calls==0)
BusCourseCheckPlacement={dimension=71,corner={10,20,400},portEnd={10,250,400},waterfrontEnd={240,20,400}}
dimension=0;assert(run('mount'):find('Join',1,true) and #calls==0);dimension=71
state='stopped';assert(run('mount'):find('Start',1,true));state='running'
assert(run('port1'):find('Mount the course',1,true))
local current=kit.mountBusCourseCheck;kit.mountBusCourseCheck=nil
assert(run('mount'):find('current gsa_bus_course kit required',1,true) and #calls==0 and active==nil)
kit.mountBusCourseCheck=current
active={};local other=active
assert(run('mount'):find('already_mounted',1,true))
run('stop');assert(active==other and not other.dead);active=nil
assert(run('mount'):find('Mounted locally',1,true))
local first=active
assert(run('mount'):find('already mounted',1,true))
assert(run('port1','extra'):find('Use mount',1,true))
for _,region in ipairs({'port','waterfront'}) do
    for i=1,3 do
        local action=region..i
        local result=run(action)
        assert(result:find('0.003 m',1,true) and result:find('5.62 m',1,true))
        assert(calls[#calls]==string.format('bus_stop_%s_%02d',region,i))
    end
end
local lane=run('lane')
assert(lane:find('inside painted lane',1,true) and lane:find('500902.249',1,true) and lane:find('No capture or clock proof',1,true))
local join=run('join')
assert(join:find('port_side 0.004 m',1,true) and join:find('waterfront_side -0.006 m',1,true))
-- A previous kit's owner cannot release a later mount owned by another caller.
first.dead=true;active={};other=active
run('stop');assert(active==other and not other.dead)
active=nil
run('mount');first=active
events.onClientElementDimensionChange(71,72);assert(first.dead and active==nil)
run('mount');first=active
events.onClientResourceStop();assert(first.dead and active==nil)
print('GSA_MTA_BUS_COURSE_CHECK_CONSOLE_PASS 6 4')
