local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_auto_camera_coverage_reference.lua')
local A,J=GSA.originalAutoCameraCoverageReference,GSA.codec
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_synthesis_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.source.implementation_blob=='dfe6c3843297f13eecbed8ae7d44f122e8db542f')
assert(d.constants.min_move_m==1.75 and d.constants.min_turn_rad==.24 and d.constants.failure_cooldown_s==2 and d.constants.max_lens_obstruction==.2)
local count=0
for _,seq in ipairs(d.sequences) do
    local before=J.encode(seq)
    local result=assert(A.sequence(seq),seq.id)
    assert(#result==#seq.steps)
    for i,s in ipairs(seq.steps) do
        count=count+1
        local actual=s.expected
        for k,v in pairs(actual) do assert(result[i][k]==v,seq.id..':'..i..':'..k) end
        for k in pairs(result[i]) do assert(actual[k]~=nil) end
    end
    assert(J.encode(seq)==before)
end
assert(#d.sequences==4 and count==32)
assert(A.sequence({steps={{operation='manual',manual=1}}})==nil)
assert(A.sequence({steps={{operation='record',position_enu={0,0},heading_rad=0,passed=true,lens_exceeded=false}}})==nil)
assert(A.sequence({steps={{operation='step',dt_s=1,lens_obstruction=1.01}}})==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/auto_camera_coverage_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No photo or mission events') end
dofile(resource..'/server/auto_camera_coverage_reference.lua')
local h=assert(registered.gsaautocoverage)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};h(players[i],'gsaautocoverage',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'manual')
 has(notes[2].line,lang=='pt' and '1,75 m' or '1.75 m')
 has(notes[3].line,'2 s')
 has(notes[4].line,lang=='pt' and 'Traço preparado' or 'Prepared trace')
end
notes={};h({},'gsaautocoverage','en');assert(#notes==0)
notes={};h(players[1],'gsaautocoverage','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsaautocoverage','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_AUTO_CAMERA_COVERAGE_PASS 4 32 2')
