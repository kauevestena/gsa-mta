local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_city_lens_cleaning_reference.lua')
local A,J=GSA.originalCityLensCleaningReference,GSA.codec
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_received_events_reference_not_mission_gate')
assert(d.source.original_revision=='babe171a62490d7e338d924fbfa574ca68148340')
assert(d.source.early_blob=='6ef3d9ba2f79de51e7251a9f55fafad3563c73f2' and d.source.faction_blob=='551cbdace6f920fadc0134a7934fe31a035120d7')
assert(#d.sequences==4)
local count=0
for _,seq in ipairs(d.sequences) do
    local before=J.encode(seq)
    local result=assert(A.sequence(seq),seq.id)
    assert(#result==#seq.steps)
    for i,s in ipairs(seq.steps) do
        local actual=result[i]
        assert(#actual==4 and math.abs(actual[1]-s.expected[1])<1e-12 and math.abs(actual[2]-s.expected[2])<1e-12,seq.id..':'..i)
        assert(actual[3]==s.expected[3] and actual[4]==s.expected[4],seq.id..':'..i)
        count=count+1
    end
    assert(J.encode(seq)==before)
end
assert(count==23)
local r=d.tracker_round_trip
local saved=assert(A.tracker_snapshot(r.initial_obstruction,r.elapsed_before_export_s))
assert(saved.cleaning_seconds==nil and saved.latched_request==nil)
local restored=assert(A.restore_tracker(saved))
assert(restored.obstruction==r.obstruction_after_import and restored.cleaning_seconds==r.elapsed_after_import_s)
for _,s in ipairs({{operation='splatter',event='unknown'},{operation='tick',dt_s=-1,speed_mps=0,held=true,warning=false},
    {operation='tick',dt_s=1,speed_mps=math.huge,held=true,warning=false},{operation='tick',dt_s=1,speed_mps=0,held=0,warning=false},
    {operation='tick',dt_s=1,speed_mps=0,held=true,warning='false'},{operation='wrong'}}) do
    assert(A.sequence({initial_obstruction=.45,steps={s}})==nil)
end
assert(A.sequence({initial_obstruction=1.01,steps={}})==nil and A.restore_tracker({lens_obstruction=-1})==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
local meta=read(resource..'/meta.xml')
assert(meta:find('<script src="core/original_city_lens_cleaning_reference.lua" type="server" />',1,true))
assert(meta:find('<script src="server/city_lens_cleaning_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No weather or photo events') end
dofile(resource..'/server/city_lens_cleaning_reference.lua')
local h=assert(registered.gsacityclean)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
    notes={};h(players[i],'gsacityclean',lang);assert(#notes==3)
    for _,n in ipairs(notes) do assert(n.to==players[i]) end
    has(notes[1].line,'45%');has(notes[1].line,'0 s');has(notes[2].line,'0%')
    has(notes[3].line,lang=='pt' and 'Exemplo preparado' or 'Prepared original example')
end
notes={};h({},'gsacityclean','en');assert(#notes==0)
notes={};h(players[1],'gsacityclean','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsacityclean','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_CITY_LENS_CLEANING_PASS 4 23 1 2')
