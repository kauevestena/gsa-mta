local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_heading_reference.lua')
local H,J=GSA.originalHeadingReference,GSA.codec
local function read(path)
 local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
local d=J.decode(read(fixture))
assert(d.scope=='original_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.profiles_deg['0']==3 and d.profiles_deg['1']==2 and d.profiles_deg['2']==1)
assert(#d.cases==9)
for _,c in ipairs(d.cases) do
 local before=J.encode(c)
 local v=assert(H.observe_prepared(c),c.id)
 for k,x in pairs(c.expected) do
    if type(x)=='number' then assert(math.abs(v[k]-x)<1e-6,c.id..':'..k) else assert(v[k]==x,c.id..':'..k) end
 end
 for k in pairs(v) do assert(c.expected[k]~=nil) end
 assert(J.encode(c)==before)
end
local s=d.sequence
local q=assert(H.availability_sequence(s.initial_sequence,s.reliable))
assert(q.independent_draws==s.expected_independent_draws and #q.sequence==#s.expected_sequence)
for i,v in ipairs(q.sequence) do assert(v==s.expected_sequence[i]) end
assert(H.observe_prepared({})==nil and H.availability_sequence(0,{true,1})==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/heading_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No event changes') end
function getElementRotation() error('No live heading data') end
dofile(resource..'/server/heading_reference.lua')
local f=assert(registered.gsaheading)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};f(players[i],'gsaheading',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'-178');has(notes[3].line,'3')
 has(notes[2].line,lang=='pt' and 'ausentes' or 'missing')
 has(notes[4].line,lang=='pt' and 'Exemplos preparados' or 'Prepared examples')
end
notes={};f({},'gsaheading','en');assert(#notes==0)
notes={};f(players[1],'gsaheading','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};f(players[1],'gsaheading','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_HEADING_PASS 9 1 2')
