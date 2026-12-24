local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_camera_quality_reference.lua')
local A,J=GSA.originalCameraQualityReference,GSA.codec
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_synthesis_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.source.implementation_blob=='c640507953599f75001fc6b872a81d23f2bc0f90' and d.source.profile_blob=='f784bedfdaca081644c11ba1ccf0de1f366a9b63')
assert(d.profile.max_blur_px==3 and d.profile.max_clipping_fraction==.2 and d.profile.max_lens_obstruction_fraction==.2
    and d.profile.day_exposure_s==1/500 and d.profile.night_exposure_s==1/60 and d.profile.readout_s==.01)
local accepted=0
for _,c in ipairs(d.cases) do
    local before=J.encode(c)
    local actual=assert(A.evaluate(c),c.id)
    for k,v in pairs(c.expected) do
        if type(v)=='number' then assert(type(actual[k])=='number' and math.abs(actual[k]-v)<1e-12,c.id..':'..k)
        else assert(actual[k]==v,c.id..':'..k) end
    end
    for k in pairs(actual) do assert(c.expected[k]~=nil) end
    if actual.passed then accepted=accepted+1 end
    assert(before==J.encode(c))
end
assert(#d.cases==11 and accepted==3)
local c=d.cases[1]
c.sun_angle_deg=181;assert(A.evaluate(c)==nil);c.sun_angle_deg=10
c.prepared_max_blur_px=-1;assert(A.evaluate(c)==nil);c.prepared_max_blur_px=3
c.visible_feature_count=1.5;assert(A.evaluate(c)==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/camera_quality_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No photo or mission events') end
dofile(resource..'/server/camera_quality_reference.lua')
local h=assert(registered.gsacameraquality)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};h(players[i],'gsacameraquality',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'1/500 s')
 has(notes[2].line,'20%')
 has(notes[3].line,lang=='pt' and '24,5%' or '24.5%')
 has(notes[4].line,lang=='pt' and 'Exemplo preparado' or 'Prepared example')
end
notes={};h({},'gsacameraquality','en');assert(#notes==0)
notes={};h(players[1],'gsacameraquality','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsacameraquality','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_CAMERA_QUALITY_PASS 11 3 2')
