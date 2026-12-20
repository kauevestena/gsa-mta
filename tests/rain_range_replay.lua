local resource, dir=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/tunnel_pose.lua')
dofile(resource..'/core/rain_reference_layout.lua')
dofile(resource..'/core/rain_range_replay.lua')
local J,R,T=GSA.codec,GSA.rain_range_replay,GSA.tunnel_pose

local function read(name)
    local trace=assert(io.open(dir..'/'..name,'rb'))
    local result=J.decode(assert(trace:read('*a')))
    assert(trace:close())
    return result
end

local inputs,results=read('inputs.json'),read('expected.json')
assert(inputs.suite=='hist-08-original-range-replay/0.1.0' and results.suite==inputs.suite)
assert(#inputs.cases==6)
local accepted=0
for _,case in ipairs(inputs.cases) do
    local row=assert(results.cases[case.id])
    local measured=assert(R.observe(case.pose_enu_m,case.heading_rad,case.tick))
    assert(measured.station==row.observation.station and measured.corridor==inputs.area_id)
    assert(measured.position_enu_m==nil and measured.heading_rad==nil and measured.zupt_portal==nil)
    for _,side in ipairs({'front','rear'}) do
        for _,key in ipairs({'origin','east','north','up'}) do
            assert(math.abs(measured[side][key]-row.observation[side][key])<2e-9,case.id)
        end
    end
    local before=J.encode(row.observation)
    local ok,pose=pcall(R.solve,row.observation,case.time_s)
    assert(J.encode(row.observation)==before)
    if row.solve==J.null then
        assert(not ok and string.find(pose,'outside Waterfront range envelope',1,true),case.id)
    else
        assert(ok and pose.time_s==row.solve.time_s,case.id)
        assert(math.abs(pose.heading_rad-row.solve.heading_rad)<1e-8,case.id)
        for i=1,3 do assert(math.abs(pose.position_enu_m[i]-row.solve.position_enu_m[i])<1e-7,case.id) end
        accepted=accepted+1
    end
end
assert(accepted==4)
local raw,t=R.reference_packet()
assert(J.encode(raw)==J.encode(results.cases['nominal-lane'].observation) and t==7)
for _,mutate in ipairs({
    function(r) r.corridor='port_tunnel' end,
    function(r) r.zupt_portal=0 end,
    function(r) r.station=-1 end,
    function(r) r.station=31 end,
    function(r) r.rear.up=25 end,
    function(r) r.front.origin=0 end,
    function(r) r.rear=r.front end,
}) do
    local b=J.decode(J.encode(raw));mutate(b)
    assert(not pcall(R.solve,b,t))
end
assert(not pcall(T.solve,raw,t),'rain ranges cannot become a tunnel pose')
print('GSA_MTA_RAIN_RANGE_REPLAY_PASS 6')

local person,other,npc={},{},{}
local handler,lines
function isElement(v) return v==person or v==other or v==npc end
function getElementType(v) return v==npc and 'ped' or 'player' end
function addCommandHandler(n,h) assert(n=='gsarainpractice' and not handler);handler=h end
function outputChatBox(text,player) assert(player==person and #text<=256);lines[#lines+1]=text end
function getPlayerAccount() error('read-only replay must not check account or storage') end
function getElementPosition() error('replay must not read the player or live coordinates') end
function getPedOccupiedVehicle() error('replay must not read a live vehicle') end
function getTime() error('replay must not inspect weather or clock') end
GSA.rain_recipe={review=function() error('range replay must not change Office upload') end}
dofile(resource..'/server/rain_practice.lua')
lines={}
handler(false,'gsarainpractice','layout','ranges')
handler(npc,'gsarainpractice','layout','ranges')
assert(#lines==0)
handler(person,'gsarainpractice','layout','ranges')
assert(#lines==2)
assert(lines[1]:find('Station 4, eight recorded ranges',1,true) and
       lines[1]:find('E 501390.300 / N 7400836.900 / U 99.950',1,true) and
       lines[1]:find('heading 11.54 deg',1,true),lines[1])
assert(lines[2]:find('used no capture pose',1,true) and lines[2]:find('not the driving lane or Office crop',1,true))
print('GSA_MTA_RAIN_RANGE_PRACTICE_PASS')
