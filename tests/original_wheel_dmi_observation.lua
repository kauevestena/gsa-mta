local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_wheel_dmi_reference.lua')
local W,J=GSA.originalWheelDmiReference,GSA.codec
local function read(path)
 local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
local d=J.decode(read(fixture))
assert(d.scope=='original_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.constants.rate_hz==20 and d.constants.nominal_dt_s==.05 and d.constants.base_sigma_m_s==.02)
assert(d.constants.nominal_initial_scale_error==.005 and d.constants.max_wet_slip_fraction==.2 and d.constants.wet_longitudinal_variance_multiplier==25)
assert(#d.cases==11)
for _,c in ipairs(d.cases) do
 local before=J.encode(c)
 local q=assert(W.observe_prepared(c),c.id)
 for k,v in pairs(c.expected) do
    if type(v)=='number' then assert(math.abs(q[k]-v)<1e-12,c.id..':'..k) else assert(q[k]==v,c.id..':'..k) end
 end
 for k in pairs(q) do assert(c.expected[k]~=nil,'unexpected observation data: '..k) end
 assert(J.encode(c)==before)
end
assert(W.observe_prepared({})==nil)
local bad=J.decode(J.encode(d.cases[1]));bad.wet_lockup=true;assert(W.observe_prepared(bad)==nil)
bad.wet_lockup=false;bad.prepared_standard_normal_draw=0/0;assert(W.observe_prepared(bad)==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/wheel_dmi_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No event changes') end
function getElementVelocity() error('No live vehicle data') end
dofile(resource..'/server/wheel_dmi_reference.lua')
local f=assert(registered.gsawheeldmi)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};f(players[i],'gsawheeldmi',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'10.05');has(notes[1].line,'8.04')
 has(notes[2].line,'0.02');has(notes[2].line,'0.10');has(notes[2].line,'25')
 has(notes[3].line,'0.00');has(notes[4].line,lang=='pt' and 'Exemplos preparados' or 'Prepared examples')
end
notes={};f({},'gsawheeldmi','en');assert(#notes==0)
notes={};f(players[1],'gsawheeldmi','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};f(players[1],'gsawheeldmi','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_WHEEL_DMI_PASS 11 2')
