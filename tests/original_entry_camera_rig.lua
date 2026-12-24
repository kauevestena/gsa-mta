local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_entry_camera_rig_reference.lua')
local R,J=GSA.originalEntryCameraRigReference,GSA.codec
local function read(p) local f=assert(io.open(p,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_core_agenda_reference_not_live_equipment_or_mission_gate')
assert(d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.source.blobs['src/Gsa.Core/Sensors/Camera/PlatformCameraRigs.cs']=='5adeca2ae4297e1dd49d76e14800991588aef541')
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)=='number' then return math.abs(a-b)<1e-12 end
    if type(a)~='table' then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local count=0
for _,row in ipairs(d.cases) do
    local r=assert(R.configuration(row.mode))
    assert(equal(r.common,d.common) and r.storage_capacity_units==row.storage_capacity_units and equal(r.sensors,row.sensors))
    local t=assert(R.prepared_four_polls(row.mode))
    for k,v in pairs(t) do assert(equal(v,row[k]),row.mode..':'..k) end
    count=count+t.expected_samples
    r.sensors[1].lever_arm_body_m[1]=500
    assert(equal(R.configuration(row.mode).sensors,row.sensors))
end
assert(#d.cases==4 and count==20)
assert(R.configuration('van')==nil and R.prepared_four_polls('bad')==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/entry_camera_rig_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No camera or mission events') end
dofile(resource..'/server/entry_camera_rig_reference.lua')
local h=assert(registered.gsacamerarig)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
    for _,row in ipairs(d.cases) do
        notes={};h(players[i],'gsacamerarig',row.mode,lang)
        assert(#notes==#row.sensors+3)
        for _,n in ipairs(notes) do assert(n.to==players[i]) end
        has(notes[1].line,tostring(row.storage_capacity_units))
        for j,s in ipairs(row.sensors) do has(notes[j+1].line,s.sensor_id);has(notes[j+1].line,tostring(s.range_m)..' m') end
        has(notes[#notes-1].line,tostring(row.expected_samples)..(lang=='pt' and ' amostras' or ' samples'))
        has(notes[#notes].line,lang=='pt' and 'não instala' or 'no installation')
        if row.mode=='scooter' then has(notes[3].line,lang=='pt' and '(-1,00; 0,00; 0,00)' or '(-1.00; 0.00; 0.00)') end
    end
end
notes={};h({},'gsacamerarig','scooter');assert(#notes==0)
notes={};h(players[1],'gsacamerarig','van');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsacamerarig','scooter','bad');assert(#notes==1)
notes={};h(players[1],'gsacamerarig','scooter','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_ENTRY_CAMERA_RIG_PASS 4 20 2')
