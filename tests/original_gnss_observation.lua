local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_gnss_observation_reference.lua')
local G,J=GSA.originalGnssObservationReference,GSA.codec
local function read(path)
 local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
local d=J.decode(read(fixture))
assert(d.scope=='original_synthesis_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.profiles_m.gnss_cellphone==3 and d.profiles_m.gnss_navigation==1.5 and d.profiles_m.gnss_dgnss==.5 and d.profiles_m.gnss_rtk_float==.15 and d.profiles_m.gnss_rtk_fix==.03 and #d.cases==10)
for _,c in ipairs(d.cases) do
 local before=J.encode(c)
 local q=assert(G.observe_prepared(c),c.id)
 for k,v in pairs(c.expected) do
    if type(v)=='number' then assert(math.abs(q[k]-v)<1e-10,c.id..':'..k)
    elseif type(v)=='table' and v~=J.null then
        assert(#q[k]==#v)
        for i,n in ipairs(v) do assert(math.abs(q[k][i]-n)<1e-10,c.id..':'..k) end
    else assert(q[k]==v,c.id..':'..k) end
 end
 for k in pairs(q) do assert(c.expected[k]~=nil,'unexpected output: '..k) end
 assert(J.encode(c)==before)
end
assert(G.observe_prepared({})==nil)
local bad=J.decode(J.encode(d.cases[1]));bad.dop_override=.9;assert(G.observe_prepared(bad)==nil)
bad.dop_override=1;bad.prepared_local_multipath_enu_m[3]=.1;assert(G.observe_prepared(bad)==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/gnss_observation_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No event changes') end
function getElementPosition() error('No live position data') end
dofile(resource..'/server/gnss_observation_reference.lua')
local f=assert(registered.gsagnssobs)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};f(players[i],'gsagnssobs',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'1.8');has(notes[1].line,'2.7');has(notes[1].line,'103.40')
 has(notes[2].line,lang=='pt' and 'indisponível' or 'unavailable')
 has(notes[3].line,lang=='pt' and 'autônomo' or 'autonomous')
 has(notes[4].line,lang=='pt' and 'Exemplos preparados' or 'Prepared examples')
end
notes={};f({},'gsagnssobs','en');assert(#notes==0)
notes={};f(players[1],'gsagnssobs','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};f(players[1],'gsagnssobs','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_GNSS_OBSERVATION_PASS 10 2')
