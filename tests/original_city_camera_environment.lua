local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_city_camera_environment_reference.lua')
local A,J=GSA.originalCityCameraEnvironmentReference,GSA.codec
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_synthesis_reference_not_mission_gate')
assert(d.source.original_revision=='babe171a62490d7e338d924fbfa574ca68148340')
assert(d.source.city_blob=='5e888a02d18e9a2795c3b68ca8f1baaa5a8c238a')
assert(#d.cases==14)
for _,s in ipairs(d.cases) do
    local before=J.encode(s)
    local actual=assert(A.evaluate(s),s.id)
    for k,v in pairs(s.expected) do
        if type(v)=='number' then assert(math.abs(actual[k]-v)<1e-12,s.id..':'..k)
        else assert(actual[k]==v,s.id..':'..k) end
    end
    for k in pairs(actual) do assert(s.expected[k]~=nil) end
    assert(J.encode(s)==before)
end
for _,bad in ipairs({{speed_mps=math.huge},{rain_intensity=-.1},{persistent_obstruction_fraction=1.01},
    {is_night=0},{is_raining='false'},{speed_mps=0/0}}) do
    local s={is_night=true,is_raining=true,speed_mps=2,rain_intensity=1,persistent_obstruction_fraction=0}
    for k,v in pairs(bad) do s[k]=v end
    assert(A.evaluate(s)==nil)
end
assert(A.evaluate({})==nil and GSA.ledger==nil and GSA.progression==nil)
local meta=read(resource..'/meta.xml')
assert(meta:find('<script src="core/original_city_camera_environment_reference.lua" type="server" />',1,true))
assert(meta:find('<script src="server/city_camera_environment_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No weather or photo events') end
dofile(resource..'/server/city_camera_environment_reference.lua')
local h=assert(registered.gsacitylens)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
    notes={};h(players[i],'gsacitylens',lang);assert(#notes==4)
    for _,n in ipairs(notes) do assert(n.to==players[i]) end
    for _,v in ipairs({'12%','20%','40%'}) do has(notes[1].line,v) end
    has(notes[2].line,'65%');has(notes[3].line,'20%')
    has(notes[4].line,lang=='pt' and 'Exemplo preparado' or 'Prepared original example')
end
notes={};h({},'gsacitylens','en');assert(#notes==0)
notes={};h(players[1],'gsacitylens','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsacitylens','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_CITY_CAMERA_ENVIRONMENT_PASS 14 7 2')
