local resource,file=assert(arg[1]),assert(arg[2])
GSA={};dofile(resource..'/core/codec.lua')
local f=assert(io.open(file,'rb'));local fixture=GSA.codec.decode(f:read('*a'));f:close()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #fixture.cases==6 and #fixture.cues==7)
local p,q,v={},{},{};local handler;local calls={}
function addCommandHandler(n,h) assert(n=='gsatunneldisplay');handler=h end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
function outputChatBox(s,x) assert(x==p or x==q);calls[#calls+1]={s,x} end
local function blocked() error('Accessed live state') end
getPlayerAccount,getAccountData,setAccountData,getElementPosition,givePlayerMoney,triggerEvent,triggerClientEvent=
blocked,blocked,blocked,blocked,blocked,blocked,blocked
dofile(resource..'/server/original_tunnel_presentation.lua')
local api=GSA.originalTunnelPresentation
local cues={};for _,c in ipairs(fixture.cues) do cues[c.id]=c end
local function eq(a,b,n)
    for i=1,n do if b[i]==GSA.codec.null then assert(a[i]==nil) else assert(a[i]==b[i]) end end
end
local function has(text)
    for line in text:gmatch("[^\n]+") do
        local found=false;for _,c in ipairs(calls) do if c[1]=='[GSA Tunnel Display] '..line then found=true end end
        assert(found,line)
    end
end
for _,lang in ipairs({'en','pt'}) do
    local player=lang=='en' and p or q;local locale=lang=='en' and 'en-US' or 'pt-BR'
    for _,c in ipairs(fixture.cues) do assert(api.cue(lang,c.id)==c.text[locale]) end
    for i,c in ipairs(fixture.cases) do
        local row=assert(api.read(lang,c.id));local e=c.expected
        assert(api.ids()[i]==c.id);eq(row.field_args,e.field_args,4)
        assert(row.field_text==(cues["city.lidar.capture_status"].text[locale]:gsub("{(%d+)}",function(i) return tostring(e.field_args[tonumber(i)+1]) end)))
        calls={};handler(player,nil,lang,c.id)
        assert(calls[1][1]:find(lang=='en' and 'not approval or payment' or 'não aprovação ou pagamento',1,true))
        has(row.field_text)
        for _,call in ipairs(calls) do assert(call[2]==player) end
        if e.report_args~=GSA.codec.null then
            eq(row.report_args,e.report_args,7);has(row.report_text)
            if e.report_args[6]==GSA.codec.null or e.report_args[7]==GSA.codec.null then assert(row.report_text:find("—",1,true)) end
        else assert(not row.report_args and not row.report_text) end
        assert(#e.revisit_ranges==#row.revisit_ranges)
        local labels={}
        for k,g in ipairs(e.revisit_ranges) do eq(row.revisit_ranges[k],g,2);labels[#labels+1]=g[1].."–"..g[2].." m" end
        if #labels>0 then
            assert(row.revisit_text==(cues["city.tunnel.gaps"].text[locale]:gsub("{0}",table.concat(labels,", "))))
            has(row.revisit_text)
        else assert(not row.revisit_text) end
        local expected=cues[e.feedback];assert(row.feedback==(expected and expected.id))
        if expected then has(expected.text[locale]) end
        assert(row.passed==nil and row.payout==nil)
    end
    calls={};handler(player,nil,lang,'briefing');assert(#calls==3);has(cues["city.tunnel.portal_observed"].text[locale])
    calls={};handler(player,nil,lang,'list');assert(#calls==7)
end
assert(api.read('en','two-portals-density-gap').report_text=="Portal stops 2/2 · Cells at target density 44/50 (88.0%, target 90%)\nRoad density 5.0 pts/m² · Worst check panel RMSE 0.150 m (≤0.20 m) · Relative height RMSE 0.081 m (≤0.10 m)")
assert(api.read('pt','two-portals-missing-plate').report_text:find("RMSE altimétrico relativo — m",1,true))
local a=api.read('en',fixture.cases[4].id);a.revisit_ranges[1][1]=999;assert(api.read('en',a.id).revisit_ranges[1][1]==40)
assert(not api.read('bad','list') and not api.read('en','bad'));calls={};handler(v,nil,'en','list');assert(#calls==0)
handler(p,nil,'en','bad');assert(#calls==1)
print('GSA_MTA_HIST06_FIELD_OFFICE_PRESENTATION_PASS 6 2')
