local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_zupt_reference.lua')
local Z,J=GSA.originalZuptReference,GSA.codec
local function read(path)
    local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
local d=J.decode(read(fixture))
assert(d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.scope=='original_reference_not_mission_gate')
assert(d.constants.gravity_m_s2==9.80665 and d.constants.duration_s==2)
assert(d.constants.speed_limit_m_s==.05 and d.constants.gyro_limit_rad_s==.01)
assert(d.constants.force_delta_limit_m_s2==.1 and d.constants.duration_tolerance_s==1e-9 and d.constants.velocity_sigma_m_s==.01)
assert(#d.scenarios==12)
for _,c in ipairs(d.scenarios) do
    local before=J.encode(c)
    local out=assert(Z.sequence(c.steps),c.id)
    assert(#out==#c.steps)
    for i,q in ipairs(out) do
        local expected=c.steps[i].expected
        assert(math.abs(q.duration_s-expected.duration_s)<1e-9,c.id)
        assert(q.triggered==expected.triggered,c.id)
    end
    assert(J.encode(c)==before)
end
assert(Z.sequence({})==nil)
local bad={count=10001,dt_s=.05,dmi_m_s=0,gyro_rad_s={0,0,0},specific_force_m_s2={0,0,9.80665}}
assert(Z.sequence({bad})==nil)
bad.count=1;bad.dmi_m_s=0/0;assert(Z.sequence({bad})==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/zupt_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to)
    assert(to==players[1] or to==players[2])
    assert(#line<=256,line)
    notes[#notes+1]={line=line,to=to}
end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No event changes') end
function getElementVelocity() error('No live vehicle data') end
dofile(resource..'/server/zupt_reference.lua')
local f=assert(registered.gsazupt)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
    notes={};f(players[i],'gsazupt',lang)
    assert(#notes==4)
    for _,n in ipairs(notes) do assert(n.to==players[i]) end
    has(notes[1].line,'1.95');has(notes[1].line,'2.00')
    has(notes[2].line,'0.00')
    has(notes[3].line,lang=='pt' and 'não' or 'no')
    has(notes[4].line,lang=='pt' and 'Exemplo preparado' or 'Prepared example')
end
notes={};f({},'gsazupt','en');assert(#notes==0)
notes={};f(players[1],'gsazupt','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};f(players[1],'gsazupt','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_ZUPT_SEQUENCE_PASS 12 2')
