local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_cell_multipath_reference.lua')
local A,J=GSA.originalCellMultipathReference,GSA.codec
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_synthesis_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#d.cases==12)
local valid,invalid=0,0
local results={}
for _,row in ipairs(d.cases) do
 local before=J.encode(row)
 local q=assert(A.evaluate(row,row.expected.prepared_open_uniform),row.id)
 local e=row.expected
 assert(q.accepted==e.accepted)
 if q.accepted then
    valid=valid+1
    assert(q.horizontal_norm_m==e.horizontal_norm_m)
    if e.angle_rad==J.null then assert(q.angle_rad==J.null) else assert(math.abs(q.angle_rad-e.angle_rad)<1e-12) end
    assert(#q.multipath_enu_m==3 and q.multipath_enu_m[3]==0)
    for j=1,3 do assert(math.abs(q.multipath_enu_m[j]-e.multipath_enu_m[j])<1e-11,row.id..':'..j) end
    results[row.id]=q.multipath_enu_m
 else
    invalid=invalid+1;assert(q.multipath_enu_m==J.null)
 end
 assert(J.encode(row)==before)
end
assert(valid==8 and invalid==4)
assert(J.encode(results.unicode_first)==J.encode(results.unicode_repeat))
for i=1,3 do assert(math.abs(results.amplified[i]-3*results.normal[i])<1e-11) end
assert(J.encode(results.normal)~=J.encode(results.different_cell))
assert(J.encode(results.normal)~=J.encode(results.different_seed))
assert(A.evaluate(d.cases[1],0)==nil and A.evaluate(d.cases[1],1)==nil and A.evaluate(d.cases[1],J.null)==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/cell_multipath_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No event changes') end
function getElementPosition() error('No live positioning') end
dofile(resource..'/server/cell_multipath_reference.lua')
local f=assert(registered.gsacellbias)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};f(players[i],'gsacellbias',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'-0.235, -1.986, 0 m')
 has(notes[2].line,'2 → 6 m')
 has(notes[4].line,lang=='pt' and 'Amostra preparada' or 'Prepared synthesis sample')
end
notes={};f({},'gsacellbias','en');assert(#notes==0)
notes={};f(players[1],'gsacellbias','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};f(players[1],'gsacellbias','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_CELL_MULTIPATH_PASS 12 2')
