local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_attitude_gate_reference.lua')
local A,J=GSA.originalAttitudeGateReference,GSA.codec
local function read(path)
 local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
local d=J.decode(read(fixture))
assert(d.scope=='original_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.constants.time_constant_s==2 and d.constants.gravity_m_s2==9.80665 and d.constants.gravity_delta_limit_m_s2==.1)
assert(d.constants.force_norm_floor_m_s2==.001 and d.constants.forward_horizontal_floor==1e-6 and #d.cases==11)
for _,c in ipairs(d.cases) do
 local before=J.encode(c)
 local q=assert(A.evaluate(c),c.id)
 for k,v in pairs(c.expected) do
    if type(v)=='number' then assert(math.abs(q[k]-v)<1e-10,c.id..':'..k) else assert(q[k]==v,c.id..':'..k) end
 end
 for k in pairs(q) do assert(c.expected[k]~=nil) end
 assert(J.encode(c)==before)
end
assert(A.evaluate({})==nil)
local bad=J.decode(J.encode(d.cases[1]));bad.dt_s=0;assert(A.evaluate(bad)==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/attitude_gate_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No event changes') end
function getElementRotation() error('No live orientation data') end
dofile(resource..'/server/attitude_gate_reference.lua')
local f=assert(registered.gsaattitude)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};f(players[i],'gsaattitude',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'0.004988');has(notes[1].line,'0.393469')
 has(notes[2].line,'+2°');has(notes[2].line,'0.787')
 has(notes[4].line,lang=='pt' and 'Exemplos preparados' or 'Prepared examples')
end
notes={};f({},'gsaattitude','en');assert(#notes==0)
notes={};f(players[1],'gsaattitude','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};f(players[1],'gsaattitude','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_ATTITUDE_GATE_PASS 11 2')
