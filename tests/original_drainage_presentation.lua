local resource,file=assert(arg[1]),assert(arg[2])
GSA={};dofile(resource..'/core/codec.lua')
local f=assert(io.open(file,'rb'));local fixture=GSA.codec.decode(f:read('*a'));f:close()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #fixture.cases==6 and #fixture.cues==11)
local p,q,v={},{},{};local handler;local calls={}
function addCommandHandler(n,h) assert(n=='gsadraindisplay');handler=h end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
function outputChatBox(s,x) assert(x==p or x==q);calls[#calls+1]={s,x} end
local function blocked() error('Accessed live state') end
getPlayerAccount,getAccountData,setAccountData,getElementPosition,givePlayerMoney,triggerEvent,triggerClientEvent,setWeather,getWeather=
blocked,blocked,blocked,blocked,blocked,blocked,blocked,blocked,blocked
dofile(resource..'/server/original_drainage_presentation.lua')
local api=GSA.originalDrainagePresentation
local cues={};for _,c in ipairs(fixture.cues) do cues[c.id]=c end
local function present(a) return type(a)=='table' and a[1]~=nil end
local function eq(a,b,n) for i=1,n do assert(a[i]==b[i]) end end
local function has(text)
    for _,c in ipairs(calls) do if c[1]=='[GSA Drainage Display] '..text then return true end end
    return false
end
for _,lang in ipairs({'en','pt'}) do
    local player=lang=='en' and p or q;local locale=lang=='en' and 'en-US' or 'pt-BR'
    for _,c in ipairs(fixture.cues) do assert(api.cue(lang,c.id)==c.text[locale]) end
    for i,c in ipairs(fixture.cases) do
        assert(api.ids()[i]==c.id)
        local row=assert(api.read(lang,c.id));local e=c.expected
        eq(row.field_args,e.field_args,3)
        local function render(template,values) return (template:gsub("{(%d+)}",function(i) return tostring(values[tonumber(i)+1]) end)) end
        assert(row.field_text==render(cues["city.story.capture_status"].text[locale],e.field_args))
        calls={};handler(player,nil,lang,c.id)
        assert(calls[1][1]:find(lang=='en' and 'not approval or payment' or 'não aprovação ou pagamento',1,true))
        assert(calls[2][1]=='[GSA Drainage Display] '..row.field_text)
        for _,call in ipairs(calls) do assert(call[2]==player) end
        assert(present(e.office_args)==present(row.office_args))
        if present(e.office_args) then eq(row.office_args,e.office_args,4);assert(row.office_text==render(cues["city.office.survey_review"].text[locale],e.office_args) and has(row.office_text)) end
        assert(present(e.rmse_args)==present(row.rmse_args))
        if present(e.rmse_args) then eq(row.rmse_args,e.rmse_args,2);assert(has(row.rmse_text)) end
        local expected=cues[e.feedback];assert(row.feedback==(expected and expected.id))
        if expected then assert(has(expected.text[locale])) end
        if type(e.forecast_minutes)=='number' then assert(row.forecast_minutes==e.forecast_minutes and row.forecast_text==render(cues["city.office.rain_forecast"].text[locale],{e.forecast_minutes}) and has(row.forecast_text))
        else assert(row.forecast_minutes==nil and row.forecast_text==nil) end
        assert(row.passed==nil and row.payout==nil)
    end
    calls={};handler(player,nil,lang,'briefing');assert(#calls==5 and has(cues["city.office.rain_arrived"].text[locale]))
    calls={};handler(player,nil,lang,'list');assert(#calls==7)
end
assert(api.read('en','wide-baseline-needed').rmse_text=="Position RMSE 2.001 m (limit 2.00 m)")
assert(api.read('pt','wide-baseline-needed').rmse_text=="RMSE de posição 2,001 m (limite 2,00 m)")
local a=api.read('en',fixture.cases[1].id);a.field_args[1]=999;assert(api.read('en',a.id).field_args[1]==12)
assert(not api.read('bad','list') and not api.read('en','bad'));calls={};handler(v,nil,'en','list');assert(#calls==0)
handler(p,nil,'en','bad');assert(#calls==1)
print('GSA_MTA_HIST02_FIELD_OFFICE_PRESENTATION_PASS 6 2')
