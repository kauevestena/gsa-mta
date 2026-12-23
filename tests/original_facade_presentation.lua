local resource,file=assert(arg[1]),assert(arg[2])
GSA={};dofile(resource..'/core/codec.lua')
local f=assert(io.open(file,'rb'));local fixture=GSA.codec.decode(f:read('*a'));f:close()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #fixture.cases==6 and #fixture.cues==10)
local p,q,v={},{},{};local handler;local calls={}
function addCommandHandler(n,h) assert(n=='gsafacadedisplay');handler=h end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
function outputChatBox(s,x) assert(x==p or x==q);calls[#calls+1]={s,x} end
local function blocked() error('Accessed live state') end
getPlayerAccount,getAccountData,setAccountData,getElementPosition,givePlayerMoney,triggerEvent,triggerClientEvent=
blocked,blocked,blocked,blocked,blocked,blocked,blocked
dofile(resource..'/server/original_facade_presentation.lua')
local api=GSA.originalFacadePresentation
local cues={};for _,c in ipairs(fixture.cues) do cues[c.id]=c end
local function render(template,values) return (template:gsub("{(%d+)}",function(i) return tostring(values[tonumber(i)+1]) end)) end
local function eq(a,b,n) for i=1,n do assert(a[i]==b[i]) end end
for _,lang in ipairs({'en','pt'}) do
    local player=lang=='en' and p or q;local locale=lang=='en' and 'en-US' or 'pt-BR'
    for i,c in ipairs(fixture.cases) do
        assert(api.ids()[i]==c.id)
        local row=assert(api.read(lang,c.id));eq(row.field_args,c.expected.field_args,4)
        assert(row.field_text==render(cues["city.story.coverage_status"].text[locale],c.expected.field_args))
        calls={};handler(player,nil,lang,c.id)
        assert(calls[1][1]:find(lang=='en' and 'not approval or payment' or 'não aprovação ou pagamento',1,true))
        assert(calls[2][1]=='[GSA Facade Display] '..row.field_text)
        for _,call in ipairs(calls) do assert(call[2]==player) end
        if type(c.office)=='table' and c.office.matched~=nil then
            eq(row.office_args,c.expected.office_args,4);eq(row.coverage_fraction,c.expected.coverage_fraction,2)
            assert(row.office_text==render(cues["city.office.survey_review"].text[locale],c.expected.office_args))
            assert(row.coverage_template==cues["city.office.surface_coverage"].text[locale])
            assert(calls[3][1]=='[GSA Facade Display] '..row.office_text)
            local expected=cues[c.expected.feedback]
            assert(row.feedback==(expected and expected.id))
            if expected then assert(calls[#calls][1]=='[GSA Facade Display] '..expected.text[locale]) end
            if #c.office.incomplete_surfaces>0 then
                assert(row.revisit_text==render(cues["city.office.incomplete_surfaces"].text[locale],{table.concat(c.office.incomplete_surfaces,", ")}))
            else assert(not row.revisit_text) end
        else assert(not row.office_args and not row.office_text and not row.feedback and #calls==3) end
        assert(row.passed==nil and row.payout==nil)
    end
    local b=api.briefing(lang);assert(#b==3)
    for _,row in ipairs(b) do assert(row.text==cues[row.id].text[locale]) end
    calls={};handler(player,nil,lang,'briefing');assert(#calls==4)
    calls={};handler(player,nil,lang,'list');assert(#calls==7)
end
local a=api.read('en',fixture.cases[1].id);a.field_args[1]=999;assert(api.read('en',a.id).field_args[1]==20)
assert(not api.read('bad','list') and not api.read('en','bad'));calls={};handler(v,nil,'en','list');assert(#calls==0)
handler(p,nil,'en','bad');assert(#calls==1)
print('GSA_MTA_HIST01_FIELD_OFFICE_PRESENTATION_PASS 6 2')
