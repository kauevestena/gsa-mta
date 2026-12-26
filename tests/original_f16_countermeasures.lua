local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_f16_countermeasures.lua')
dofile(resource..'/core/original_territory_score.lua')
dofile(resource..'/core/original_countermeasure_score.lua')
local F,J=GSA.originalF16Reference,GSA.codec
local function read(path)
    local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
local d=J.decode(read(fixture))
local trace=J.decode(read(assert(arg[3])))
assert(trace.scope=='original_countermeasure_score_projection_only' and #trace.steps==12)
local expected={}
for i=1,5 do expected[i]=trace.steps[i].expected.scores[1] end
assert(d.scope=='original_f16_nonviolent_attention_and_community_authorization_reference')
assert(d.source.revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.constants.escort_multiplier==.5 and d.constants.disguise_multiplier==.5 and d.constants.offpeak_multiplier==.5)
assert(d.constants.cumulative_floor==.25 and d.constants.legitimate_community_id=='associacao_bairro')
assert(#d.attention_cases==19 and #d.authorization_cases==9)
for _,set in ipairs({{d.attention_cases,F.attention},{d.authorization_cases,F.authorization}}) do
    for _,c in ipairs(set[1]) do
        local before=J.encode(c)
        local q=assert(set[2](c),c.id)
        for k,v in pairs(c.expected) do assert(q[k]==v,c.id..':'..k) end
        for k in pairs(q) do assert(c.expected[k]~=nil) end
        assert(J.encode(c)==before)
    end
end
assert(F.attention({})==nil and F.authorization({})==nil)
assert(F.authorization({counterpart_id='associacao_bairro',negotiation_rank=0/0,required_hostility_rank=2})==nil)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/f16_countermeasure_reference.lua" type="server" />',1,true))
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
function getAccountData() error('Read-only reference may not access account') end
function setAccountData() error('Read-only reference may not write account') end
function createObject() error('Read-only reference may not spawn props') end
function triggerClientEvent() error('Read-only reference may not trigger events') end
dofile(resource..'/server/f16_countermeasure_reference.lua')
local f=assert(registered.gsacountermeasure)
local function contains(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
    notes={};f(players[i],'gsacountermeasure',lang)
    assert(#notes==7)
    for _,n in ipairs(notes) do assert(n.to==players[i]) end
    contains(notes[2].line,'100%');contains(notes[2].line,'50%');contains(notes[2].line,'25%')
    contains(notes[3].line,'100%');contains(notes[3].line,'0%')
    contains(notes[4].line,lang=='pt' and 'não é uma facção' or 'not a faction')
    for i=1,3 do contains(notes[5].line,('= %d'):format(expected[i])) end
    for i=4,5 do contains(notes[6].line,('= %d'):format(expected[i])) end
    contains(notes[6].line,((lang=='pt' and 'nível %d' or 'level %d'):format(trace.steps[5].expected.displayed_level)))
    contains(notes[6].line,lang=='pt' and 'não zera' or 'does not reset')
    contains(notes[7].line,lang=='pt' and 'Exemplos preparados' or 'Prepared examples only')
end
notes={};f({},'gsacountermeasure','en');assert(#notes==0)
notes={};f(players[1],'gsacountermeasure','bad');assert(#notes==1);contains(notes[1].line,'Usage:')
notes={};f(players[1],'gsacountermeasure','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_F16_COUNTERMEASURES_PASS 19 9 2')

-- Repeated calls and different players start the same fresh reference trace.
notes={};f(players[1],'gsacountermeasure','en');local first=notes[5].line..notes[6].line
notes={};f(players[2],'gsacountermeasure','en');assert(first==notes[5].line..notes[6].line)
print('GSA_MTA_F16_SCORE_LESSON_PASS 5 2')
