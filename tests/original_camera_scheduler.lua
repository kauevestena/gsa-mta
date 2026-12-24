local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_camera_scheduler_reference.lua')
local A,J=GSA.originalCameraSchedulerReference,GSA.codec
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_synthesis_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.profile.rate_hz==2 and d.profile.physics_ticks_per_second==60 and d.profile.tick_interval==30 and d.profile.max_pending_samples==1 and d.profile.max_backlog_seconds==.5)
assert(#d.sequences==2)
local steps=0
for _,t in ipairs(d.sequences) do
 local before=J.encode(t)
 local q=assert(A.sequence(t),t.id)
 assert(#q==#t.steps)
 for i,s in ipairs(t.steps) do
    steps=steps+1
    for k,v in pairs(s.expected) do assert(q[i][k]==v,t.id..':'..i..':'..k) end
    for k in pairs(q[i]) do assert(s.expected[k]~=nil) end
 end
 assert(J.encode(t)==before)
end
assert(steps==14)
assert(A.sequence({initial_sequence=0,steps={{operation='drain',max_to_drain=-1}}})==nil)
assert(A.sequence({initial_sequence=0,steps={{operation='capture',tick=.5,auto_drain=true}}})==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/camera_scheduler_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No photo or mission events') end
dofile(resource..'/server/camera_scheduler_reference.lua')
local f=assert(registered.gsacameraqueue)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};f(players[i],'gsacameraqueue',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'2 Hz / 60 ticks')
 has(notes[2].line,'Tick 30:')
 has(notes[3].line,'Tick 60:')
 has(notes[4].line,lang=='pt' and 'Traço preparado' or 'Prepared trace')
end
notes={};f({},'gsacameraqueue','en');assert(#notes==0)
notes={};f(players[1],'gsacameraqueue','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};f(players[1],'gsacameraqueue','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_CAMERA_SCHEDULER_PASS 14 2')
