local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_lens_contamination_reference.lua')
local A,J=GSA.originalLensContaminationReference,GSA.codec
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_synthesis_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.source.implementation_blob=='22f827f1b8f83a20c715a4a4cd17d71c3cb36148')
assert(d.constants.rain_obstruction_per_second_at_full_intensity==.08 and d.constants.required_stopped_seconds==3
    and d.constants.max_stopped_speed_exclusive_mps==.1 and d.constants.cleaning_time_epsilon_s==1e-9)
local count=0
for _,seq in ipairs(d.sequences) do
    local before=J.encode(seq)
    local result=assert(A.sequence(seq),seq.id)
    assert(#result==#seq.steps)
    for i,s in ipairs(seq.steps) do
        count=count+1
        local actual,e=result[i],s.expected
        assert(math.abs(actual.obstruction-e.obstruction)<1e-12,seq.id..':'..i)
        assert(math.abs(actual.accumulated_cleaning_s-e.accumulated_cleaning_s)<1e-12,seq.id..':'..i)
        assert(actual.cleaned==e.cleaned,seq.id..':'..i)
        for k in pairs(actual) do assert(e[k]~=nil) end
    end
    assert(J.encode(seq)==before)
end
assert(#d.sequences==5 and count==24)
for _,s in ipairs({{operation='rain',dt_s=1,rain_intensity=1.01},{operation='rain',dt_s=-1,rain_intensity=1},
    {operation='clean',dt_s=1,speed_mps=math.huge},{operation='splatter',obstruction_delta=-.1}}) do
    assert(A.sequence({initial_obstruction=0,steps={s}})==nil)
end
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/lens_contamination_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No weather or photo events') end
dofile(resource..'/server/lens_contamination_reference.lua')
local h=assert(registered.gsalensclean)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};h(players[i],'gsalensclean',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'32%')
 has(notes[2].line,'0%')
 has(notes[3].line,lang=='pt' and '0,1 m/s' or '0.1 m/s')
 has(notes[4].line,lang=='pt' and 'Exemplo preparado' or 'Prepared original example')
end
notes={};h({},'gsalensclean','en');assert(#notes==0)
notes={};h(players[1],'gsalensclean','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};h(players[1],'gsalensclean','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_LENS_CONTAMINATION_PASS 5 24 2')
