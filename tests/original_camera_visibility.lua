local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_camera_visibility_reference.lua')
local A,J=GSA.originalCameraVisibilityReference,GSA.codec
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_synthesis_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.source.implementation_blob=='2ab490d49625c645aa7c3e0a3e42d9f53468df3a')
assert(d.profile.range_m==100 and d.profile.total_sample_rays==5 and d.profile.required_unoccluded_rays==3 and d.profile.min_projected_dimension_px==16 and d.profile.min_corner_depth_exclusive_m==.05)
local function same(a,b)
    if type(a)~='table' or type(b)~='table' or a==J.null or b==J.null then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local accepted=0
for _,c in ipairs(d.cases) do
    local before=J.encode(c)
    local actual=assert(A.evaluate(c),c.id)
    assert(same(actual,c.expected),c.id)
    if actual.accepted then accepted=accepted+1 end
    assert(J.encode(c)==before)
end
assert(#d.cases==11 and accepted==3)
local c=d.cases[1]
local v=c.unoccluded_visible_rays;c.unoccluded_visible_rays=6;assert(A.evaluate(c)==nil)
c.unoccluded_visible_rays=2.5;assert(A.evaluate(c)==nil);c.unoccluded_visible_rays=v
c.privacy_review=nil;assert(A.evaluate(c)==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/camera_visibility_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No photo or mission events') end
dofile(resource..'/server/camera_visibility_reference.lua')
local h=assert(registered.gsacameravisibility)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};h(players[i],'gsacameravisibility',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'100 m')
 has(notes[2].line,'16 x 18 px')
 has(notes[3].line,lang=='pt' and '0,05 m' or '0.05 m')
 has(notes[4].line,lang=='pt' and 'Exemplo preparado' or 'Prepared example')
end
notes={};h({},'gsacameravisibility','en');assert(#notes==0)
notes={};h(players[1],'gsacameravisibility','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsacameravisibility','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_CAMERA_VISIBILITY_PASS 11 3 2')
