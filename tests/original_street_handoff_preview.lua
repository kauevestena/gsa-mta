local resource,file=assert(arg[1]),assert(arg[2])
GSA={};dofile(resource..'/core/codec.lua')
local f=assert(io.open(file,'rb'));local fixture=GSA.codec.decode(f:read('*a'));f:close()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #fixture.cases==19 and #fixture.cues==8)
local cue={};for _,c in ipairs(fixture.cues) do cue[c.id]=c end
local p,q,v={},{},{};local handler;local calls={}
function addCommandHandler(n,h) assert(n=='gsahandoff');handler=h end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
function outputChatBox(s,x) assert(x==p or x==q);calls[#calls+1]={s,x} end
local function blocked() error('Live player state must not be accessed') end
getPlayerAccount,getAccountData,setAccountData,getElementPosition,givePlayerMoney,triggerEvent,triggerClientEvent=
blocked,blocked,blocked,blocked,blocked,blocked,blocked
dofile(resource..'/server/original_street_handoff_preview.lua')
local api=GSA.originalStreetHandoffPreview
local function equal_counts(a,b) for i=1,3 do assert(a[i]==b[i]) end end
for _,lang in ipairs({'en','pt'}) do
    local player=lang=='en' and p or q;local locale=lang=='en' and 'en-US' or 'pt-BR'
    for i,c in ipairs(fixture.cases) do
        assert(api.ids()[i]==c.case_id)
        local row=assert(api.read(lang,c.case_id))
        assert(row.id==c.case_id and row.active==c.active and row.fled==c.fled)
        assert(row.office==c.office and row.eligible_unload==c.eligible_unload and row.basic_unload==c.basic_unload)
        equal_counts(row.pending,c.pending);equal_counts(row.protected,c.protected)
        local expected=cue[c.expected]
        assert(row.cue==(expected and expected.id))
        local text=expected and expected.text[locale] or (lang=='en' and 'No prompt from this slice.' or 'Nenhum aviso deste recorte.')
        if expected then assert(row.text==text) else assert(not row.text) end
        calls={};handler(player,nil,lang,c.case_id);assert(#calls==5 and calls[1][1]:find(lang=='en' and 'not an action or approval' or 'não ação nem aprovação',1,true))
        for _,call in ipairs(calls) do assert(call[2]==player) end
        assert(calls[5][1]=='[GSA Handoff Preview] '..text)
    end
    calls={};handler(player,nil,lang,'list');assert(#calls==20)
end
local row=api.read('en',fixture.cases[1].case_id);row.pending[1]=999;assert(api.read('en',row.id).pending[1]==0)
assert(not api.read('bad','list') and not api.read('en','bad'));calls={};handler(v,nil,'en','list');assert(#calls==0)
handler(p,nil,'en','bad');assert(#calls==1 and calls[1][1]:find('/gsahandoff',1,true))
handler(q,nil,'pt','list','extra');assert(#calls==2)
print('GSA_MTA_ORIGINAL_STREET_HANDOFF_PREVIEW_PASS 19 2')
