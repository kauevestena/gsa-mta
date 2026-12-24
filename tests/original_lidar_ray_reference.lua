local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/science.lua')
dofile(resource..'/core/original_lidar_ray_reference.lua')
local R,J=GSA.originalLidarRayReference,GSA.codec
local function read(p) local f=assert(io.open(p,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_per_ray_estimated_trajectory_reference_not_live_acquisition_or_mission_gate')
assert(d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and d.source.georeferencer_blob=='036ab44fb853e454438577f054226fde1667d7a3')
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)=='number' then return math.abs(a-b)<1e-10 end
    if type(a)~='table' then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
for _,c in ipairs(d.cases) do
    local x=assert(R.report(c.raw_rays,c.time_offset_s))
    local rays,offset=R.example(c.id)
    assert(equal(rays,c.raw_rays) and offset==c.time_offset_s)
    assert(equal(x,R.report(rays,offset)))
    assert(equal(x.samples,c.expected_samples),c.id)
    assert(x.rejected==c.expected_rejected and equal(x.diagnostics,c.expected_diagnostics) and x.success==c.expected_success and equal(x.spacing_m,c.expected_spacing_m))
end
assert(#d.cases==6)
local bad=R.example('one_accepted_ray')
bad[1].raw_timestamp_s=0/0
local rejected=R.report(bad,.25)
assert(not rejected.success and rejected.rejected==2 and #rejected.diagnostics==1)
assert(R.report({},math.huge)==nil and R.report({[1]={},[3]={}},0)==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/lidar_ray_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No acquisition or mission events') end
dofile(resource..'/server/lidar_ray_reference.lua')
local h=assert(registered.gsalidarposition)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
    for _,c in ipairs(d.cases) do
        notes={};h(players[i],'gsalidarposition',c.id,lang)
        assert(#notes==#c.expected_samples+3+(c.expected_rejected>0 and 1 or 0))
        for _,n in ipairs(notes) do assert(n.to==players[i]) end
        for j,r in ipairs(c.expected_samples) do has(notes[j+1].line,tostring(r.sample_id)) end
        local summary=notes[#c.expected_samples+2].line
        has(summary,lang=='pt' and 'Aceitos: '..#c.expected_samples or 'Accepted: '..#c.expected_samples)
        has(summary,lang=='pt' and 'Rejeitados: '..c.expected_rejected or 'Rejected: '..c.expected_rejected)
        if c.id=='out_of_order_and_both_window_edges' then has(summary,lang=='pt' and '0,40 m' or '0.40 m') end
        has(notes[#notes].line,lang=='pt' and 'não é aquisição real' or 'not live acquisition')
    end
end
notes={};h({},'gsalidarposition');assert(#notes==0)
notes={};h(players[1],'gsalidarposition','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsalidarposition','empty','bad');assert(#notes==1)
notes={};h(players[1],'gsalidarposition','empty','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_LIDAR_RAY_PASS 6 2')
