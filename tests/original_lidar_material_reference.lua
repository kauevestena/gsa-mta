local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_lidar_material_reference.lua')
local R,J=GSA.originalLidarMaterialReference,GSA.codec
local function read(p) local f=assert(io.open(p,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
local function near(a,b) return type(a)=='number' and type(b)=='number' and math.abs(a-b)<1e-12 end
assert(d.scope=='original_simulation_parameters_not_empirical_material_measurements_or_mission_gate')
assert(d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and d.source.material_blob=='67fd9502f88c1a3b7433382be22a6539604d7a76')
for _,m in ipairs(d.materials) do
    local row=assert(R.material(m.id))
    assert(row.id==m.id and near(row.normal_return_probability,m.normal_return_probability) and near(row.transmission_factor,m.transmission_factor))
    row.normal_return_probability=99
    assert(near(R.material(m.id).normal_return_probability,m.normal_return_probability))
end
for key,value in pairs(d.constants) do assert(near(R.constants()[key],value)) end
for _,row in ipairs(d.probability_cases) do assert(near(R.probability(row.material,row.cos_incidence,row.residual_energy),row.expected_probability),row.id) end
for _,row in ipairs(d.ranges) do assert(near(R.effective_range(row.nominal_m,row.is_raining),row.expected_m)) end
local trace=R.vegetation_trace()
assert(trace.initial_energy==d.vegetation_trace.initial_energy and trace.expected_stop_before_fourth==d.vegetation_trace.expected_stop_before_fourth)
for i,v in ipairs(d.vegetation_trace.expected_after_transmissions) do assert(near(trace.expected_after_transmissions[i],v)) end
for _,id in ipairs(d.invalid_material_ids) do assert(R.material(id)==nil and R.probability(id,1,1)==nil) end
for _,r in ipairs(d.invalid_nominal_ranges_m) do assert(R.effective_range(r,true)==nil) end
assert(R.probability('concrete',0/0,1)==nil and R.probability('concrete',1,math.huge)==nil)
assert(R.effective_range(math.huge,true)==nil and R.effective_range(50,'rain')==nil)
assert(#d.materials==6 and #d.probability_cases==11 and #d.ranges==2)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/lidar_material_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No acquisition or mission events') end
dofile(resource..'/server/lidar_material_reference.lua')
local h=assert(registered.gsalidarmaterial)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
    for _,m in ipairs(d.materials) do
        notes={};h(players[i],'gsalidarmaterial',m.id,lang)
        assert(#notes==(m.id=='vegetation' and 5 or 4))
        for _,n in ipairs(notes) do assert(n.to==players[i]) end
        has(notes[1].line,m.id)
        has(notes[3].line,'40 m')
        has(notes[#notes].line,lang=='pt' and 'não medições de campo' or 'not field measurements')
        if m.id=='vegetation' then has(notes[4].line,lang=='pt' and '6,4%' or '6.4%') end
    end
end
notes={};h({},'gsalidarmaterial');assert(#notes==0)
notes={};h(players[1],'gsalidarmaterial','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsalidarmaterial','metal','bad');assert(#notes==1)
notes={};h(players[1],'gsalidarmaterial','metal','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_LIDAR_MATERIAL_PASS 6 11 2')
