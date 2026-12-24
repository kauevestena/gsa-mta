local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_rig_overlap_reference.lua')
local R,J=GSA.originalRigOverlapReference,GSA.codec
local function read(p) local f=assert(io.open(p,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_diagnostic_summary_not_mission_gate' and d.minimum_overlap==.6)
assert(d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.source.rig_blob=='5adeca2ae4297e1dd49d76e14800991588aef541')
assert(d.source.overlap_blob=='22f827f1b8f83a20c715a4a4cd17d71c3cb36148')
local function near(a,b) return type(a)=='number' and type(b)=='number' and math.abs(a-b)<1e-12 end
for _,c in ipairs(d.cases) do
    local x=assert(R.summary(c.footprints_enu_m))
    local y=assert(R.summary(R.example(c.id)))
    assert(#x.pair_overlap==#c.expected_pair_overlap and #y.pair_overlap==#x.pair_overlap)
    for i,n in ipairs(c.expected_pair_overlap) do
        if n==J.null then assert(x.pair_overlap[i]==J.null and y.pair_overlap[i]==J.null)
        else assert(near(x.pair_overlap[i],n) and near(y.pair_overlap[i],n)) end
    end
    for _,a in ipairs({x,y}) do
        assert(near(a.original_mean,c.expected_original_mean) and a.original_summary_pass==c.expected_original_summary_pass and a.missing_pair_count==c.expected_missing_pair_count)
        assert(a.complete==(c.expected_missing_pair_count==0 and #c.expected_pair_overlap>0))
    end
end
assert(#d.cases==6)
for _,bad in ipairs({false,J.null,{[1]={0,0,1,1},[3]={0,0,1,1}},{{0,0,0,1}},{{0,0,math.huge,1}},{{0,0,0/0,1}},{{0,0,1,1,2}},{{0,0,1,1},x=true}}) do assert(R.summary(bad)==nil) end
assert(R.example('bad')==nil and R.summary({}).original_summary_pass==false)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/rig_overlap_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No camera or mission events') end
dofile(resource..'/server/rig_overlap_reference.lua')
local h=assert(registered.gsarigoverlap)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
    for _,row in ipairs(d.cases) do
        notes={};h(players[i],'gsarigoverlap',row.id,lang)
        assert(#notes==4)
        for _,n in ipairs(notes) do assert(n.to==players[i]) end
        if row.expected_missing_pair_count>0 then has(notes[1].line,lang=='pt' and 'ausente' or 'missing') end
        if row.id=='disjoint_geometry' then has(notes[1].line,lang=='pt' and '0,0%' or '0.0%') end
        has(notes[2].line,row.expected_original_summary_pass and (lang=='pt' and 'passa' or 'passes') or (lang=='pt' and 'falha' or 'fails'))
        if row.id=='partial_geometry_is_not_complete' then has(notes[3].line,lang=='pt' and 'evidência incompleta' or 'incomplete evidence') end
        has(notes[4].line,lang=='pt' and 'não é aprovação' or 'not mission acceptance')
    end
end
notes={};h({},'gsarigoverlap');assert(#notes==0)
notes={};h(players[1],'gsarigoverlap','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsarigoverlap','one_sample','bad');assert(#notes==1)
notes={};h(players[1],'gsarigoverlap','one_sample','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_RIG_OVERLAP_PASS 6 2')
