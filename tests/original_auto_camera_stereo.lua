local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_auto_camera_stereo_reference.lua')
local A,J=GSA.originalAutoCameraStereoReference,GSA.codec
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_synthesis_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.source.implementation_blob=='dfe6c3843297f13eecbed8ae7d44f122e8db542f')
assert(d.constants.default_required_views==2 and d.constants.min_trigger_baseline_m==2.2 and d.constants.recorded_view_spacing_factor==.75)
local count=0
local function equal(a,b)
    if type(a)~='table' or type(b)~='table' or a==J.null or b==J.null then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
for _,seq in ipairs(d.sequences) do
    local before=J.encode(seq)
    local r=assert(A.sequence(seq),seq.id)
    assert(#r==#seq.steps)
    for i,s in ipairs(seq.steps) do count=count+1;assert(equal(r[i],s.expected),seq.id..':'..i) end
    assert(J.encode(seq)==before)
end
assert(#d.sequences==4 and count==36)
assert(A.sequence({steps={{operation='probe',position_enu={0,0,0},visible_target_ids={1},required_views_per_target=2}}})==nil)
assert(A.sequence({steps={{operation='record',position_enu={0,0},observed_target_ids={'target'},passed=true,lens_exceeded=false}}})==nil)
assert(A.sequence({steps={{operation='rebuild',samples={{estimated_position_enu={0,0,0},observed_target_ids={'target'},passed=1}}}}})==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/auto_camera_stereo_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No camera or mission events') end
dofile(resource..'/server/auto_camera_stereo_reference.lua')
local h=assert(registered.gsaautostereo)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};h(players[i],'gsaautostereo',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,lang=='pt' and '2,2 m' or '2.2 m')
 has(notes[2].line,lang=='pt' and '1,65 m' or '1.65 m')
 has(notes[3].line,lang=='pt' and '1,66 m' or '1.66 m')
 has(notes[4].line,lang=='pt' and 'Traço preparado' or 'Prepared trace')
end
notes={};h({},'gsaautostereo','en');assert(#notes==0)
notes={};h(players[1],'gsaautostereo','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsaautostereo','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_AUTO_CAMERA_STEREO_PASS 4 36 2')
