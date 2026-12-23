local resource,file=assert(arg[1]),assert(arg[2])
GSA={};dofile(resource..'/core/codec.lua')
local f=assert(io.open(file,'rb'));local fixture=GSA.codec.decode(f:read('*a'));f:close()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #fixture.cases==6 and #fixture.cues==11)
local p,q,v={},{},{};local handler;local calls={}
function addCommandHandler(n,h) assert(n=='gsasidewalkdisplay');handler=h end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
function outputChatBox(s,x) assert(x==p or x==q);calls[#calls+1]={s,x} end
local function blocked() error('Accessed live state') end
getPlayerAccount,getAccountData,setAccountData,getElementPosition,givePlayerMoney,triggerEvent,triggerClientEvent=
blocked,blocked,blocked,blocked,blocked,blocked,blocked
dofile(resource..'/server/original_sidewalk_presentation.lua')
local api=GSA.originalSidewalkPresentation
local cues={};for _,c in ipairs(fixture.cues) do cues[c.id]=c end
local function present(a) return type(a)=='table' and a[1]~=nil end
local function eq(a,b,n) for i=1,n do assert(a[i]==b[i]) end end
local function has(text)
    for _,c in ipairs(calls) do if c[1]=='[GSA Sidewalk Display] '..text then return true end end
    return false
end
local function rendered(template,values,lang)
    return (template:gsub("{(%d+)([^}]*)}",function(i,fmt)
        local val=values[tonumber(i)+1];local precision=fmt:match("^:F(%d+)$")
        local s=precision and string.format("%."..precision.."f",val) or tostring(val)
        if precision and lang=="pt" then s=s:gsub("%.",",") end
        return s
    end))
end
for _,lang in ipairs({'en','pt'}) do
    local player=lang=='en' and p or q;local locale=lang=='en' and 'en-US' or 'pt-BR'
    for _,c in ipairs(fixture.cues) do assert(api.cue(lang,c.id)==c.text[locale]) end
    for i,c in ipairs(fixture.cases) do
        assert(api.ids()[i]==c.id)
        local row=assert(api.read(lang,c.id));local e=c.expected
        eq(row.field_args,e.field_args,3);assert(row.field_text==rendered(cues["city.story.capture_status"].text[locale],e.field_args,lang))
        calls={};handler(player,nil,lang,c.id)
        assert(calls[1][1]:find(lang=='en' and 'not approval or payment' or 'não aprovação ou pagamento',1,true) and has(row.field_text))
        for _,call in ipairs(calls) do assert(call[2]==player) end
        for _,pair in ipairs({{"office",4,"city.office.survey_review"},{"control_adjusted",1,"city.office.control_adjusted"},{"relative_rmse",2,"city.office.rmse_relative"}}) do
            local key,n,id=pair[1],pair[2],pair[3];local args=key..'_args';local msg=key..'_text'
            assert(present(e[args])==present(row[args]))
            if present(e[args]) then eq(row[args],e[args],n);assert(row[msg]==rendered(cues[id].text[locale],e[args],lang) and has(row[msg])) end
        end
        assert(#e.selected_section_args==#row.selected_section_args and #row.selected_section_text==#row.selected_section_args)
        for k,args in ipairs(e.selected_section_args) do
            eq(row.selected_section_args[k],args,3)
            assert(row.selected_section_text[k]==rendered(cues["city.office.sidewalk_measurement"].text[locale],args,lang) and has(row.selected_section_text[k]))
        end
        local expected=cues[e.feedback];assert(row.feedback==(expected and expected.id))
        if expected then assert(has(expected.text[locale])) end
        assert(row.passed==nil and row.payout==nil)
    end
    calls={};handler(player,nil,lang,'briefing');assert(#calls==4 and has(cues["city.office.collect_control"].text[locale]))
    calls={};handler(player,nil,lang,'list');assert(#calls==7)
end
assert(api.read('en','control-adjusted-relative-rework').relative_rmse_text=="Width and curb RMSE 0.201 m (limit 0.20 m)")
assert(api.read('pt','control-adjusted-relative-rework').relative_rmse_text=="RMSE de largura e altura da guia 0,201 m (limite 0,20 m)")
assert(api.read('pt','valid-images-not-all-adjusted').selected_section_text[1]=="sidewalk_seg_01 · largura 1,82 m · altura da guia 0,13 m")
local a=api.read('en',fixture.cases[2].id);a.selected_section_args[1][2]=999;assert(api.read('en',a.id).selected_section_args[1][2]==1.82)
assert(not api.read('bad','list') and not api.read('en','bad'));calls={};handler(v,nil,'en','list');assert(#calls==0)
handler(p,nil,'en','bad');assert(#calls==1)
print('GSA_MTA_HIST03_FIELD_OFFICE_PRESENTATION_PASS 6 2')
