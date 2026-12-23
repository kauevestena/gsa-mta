local resource,file=assert(arg[1]),assert(arg[2])
GSA={};dofile(resource..'/core/codec.lua')
local f=assert(io.open(file,'rb'));local fixture=GSA.codec.decode(f:read('*a'));f:close()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(fixture.template_id=='PROC-PAVIMENTO' and fixture.platform_level==6 and fixture.base_xp==240)
local p,q,v={},{},{};local handler;local calls={}
function addCommandHandler(n,h) assert(n=='gsapavementworksheet');handler=h end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
function outputChatBox(s,x) assert(x==p or x==q);calls[#calls+1]={s,x} end
local function forbidden() error('Touched live state') end
getPlayerAccount,getAccountData,setAccountData,givePlayerMoney,getElementPosition,triggerEvent=
forbidden,forbidden,forbidden,forbidden,forbidden,forbidden
dofile(resource..'/server/pavement_handoff_worksheet.lua')
local E=GSA.pavementHandoff.evaluate
local function check(actual,expected)
    for k,b in pairs(expected) do
        local a=actual[k]
        if type(b)=='table' and b~=GSA.codec.null then assert(GSA.codec.encode(a)==GSA.codec.encode(b),k)
        elseif b==GSA.codec.null then assert(a==nil or a==b,k)
        else assert(a==b,k) end
    end
end
for i,row in ipairs(fixture.offers) do
    local a=assert(E('offer',i));check(a,row);check(a,fixture.clock)
    for _,route in ipairs(fixture.routes) do if route.region==a.region then
        assert(a.variant==route.variant and a.sector==route.city_sector
            and a.storage_units==route.storage_units and a.route_estimate_seconds==route.route_estimate_seconds)
    end end
end
for kind,rows in pairs({board=fixture.board,upload=fixture.upload_cases,office=fixture.office_cases}) do
    for i,row in ipairs(rows) do check(assert(E(kind,i)),row) end
    assert(not E(kind,#rows+1))
end
assert(not E('offer',0) and not E('offer',7) and not E('offer',1.5))
local a=E('board',1);a.unlocked_regions[1]='bad';assert(E('board',1).unlocked_regions[1]=='old_center')
handler(v,'cmd','en','offer','1');handler(false,'cmd','en','offer','1');assert(#calls==0)
local function call(player,lang,kind,i,term)
    calls={};handler(player,'cmd',lang,kind,tostring(i));local lines={}
    for _,c in ipairs(calls) do assert(c[2]==player);lines[#lines+1]=c[1] end
    local out=table.concat(lines,'\n');assert(out:find(term,1,true),out);return out
end
for _,lang in ipairs({'en','pt'}) do
    local player=lang=='pt' and q or p
    for kind,rows in pairs({offer=fixture.offers,board=fixture.board,upload=fixture.upload_cases,office=fixture.office_cases}) do
        for i=1,#rows do call(player,lang,kind,i,'HIST-11') end
    end
end
assert(call(p,'en','offer',5,'9800 Coords'):find('City: 8 h / 12 h',1,true))
call(q,'pt','offer',6,'Modo calmo forçado')
call(p,'en','board',2,'Prepared city offers: none')
call(q,'pt','board',4,'Centro Antigo, Serra')
call(p,'en','upload',7,'allowed no')
assert(call(q,'pt','upload',2,'permitido sim'):find('5,00 m; -0,50 m/s',1,true))
call(p,'en','office',5,'Prepared review conditions pass: no')
call(q,'pt','office',1,'Condições preparadas de revisão atendidas: sim')
call(p,'en','offer',0,'/gsapavementworksheet')
print('GSA_MTA_PROC_PAVIMENTO_HANDOFF_PRACTICE_PASS 6 4 7 5 2')
