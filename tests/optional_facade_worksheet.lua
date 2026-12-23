GSA={}
dofile('resources/gsa/core/codec.lua')
local f=assert(io.open('tests/fixtures/proc-fachadas-offers.json','rb'))
local data=GSA.codec.decode(f:read('*a'));f:close()
assert(data.template_id=='PROC-FACHADAS' and data.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#data.offers==6 and #data.city_examples==6 and data.city_review.area_coverage_min==0.85)
local player, vehicle, lines, callback={}, {}, {}, nil
function isElement(v) return v==player or v==vehicle end
function getElementType(v) return v==player and 'player' or 'vehicle' end
function addCommandHandler(name,fn) assert(name=='gsafacadeworksheet' and not callback);callback=fn end
function outputChatBox(text,dst,_,_,_,color)
    assert(dst==player and color==false and #text<190,text)
    lines[#lines+1]=text
end
local function no() error('optional facade worksheet touched a live job or game state') end
getPlayerAccount,getAccountData,setAccountData,givePlayerMoney=no,no,no,no
setTime,getTime,triggerClientEvent,getElementPosition=no,no,no,no
dofile('resources/gsa/server/optional_facade_worksheet.lua')
local function call(...)
    lines={}
    callback(player,'gsafacadeworksheet',...)
    return table.concat(lines,'\n')
end
local function has(s,p) assert(s:find(p,1,true),s) end
local function short(ids)
    local x={}
    for i,id in ipairs(ids) do x[i]=id:sub(-2) end
    return table.concat(x,',')
end
for _,offer in ipairs(data.offers) do
    for _,lang in ipairs({'en','pt'}) do
        local pt=lang=='pt'
        local show=call(lang,tostring(offer.seed))
        has(show,data.title[pt and 'pt-BR' or 'en-US'])
        has(show,(short(offer.target_ids):gsub(',',', ')))
        has(show,('%d Coords / %d XP'):format(offer.base_coords,offer.base_xp))
        has(show,'HIST-01')
        has(show,pt and 'Não abre contrato' or 'No contract starts')
    end
end
for _,row in ipairs(data.city_examples) do
    for _,lang in ipairs({'en','pt'}) do
        local pt=lang=='pt'
        local function boolean(v)
            if pt then return v and 'sim' or 'não' end
            return v and 'yes' or 'no'
        end
        local x=call(lang,tostring(row.seed), tostring(row.coverage*100), tostring(row.valid_images*100),
            boolean(row.privacy),boolean(row.format),short(row.observed_ids))
        if row.approved then has(x,pt and 'Exemplo aprovado' or 'Prepared review passed')
        else has(x,pt and 'Exemplo reprovado' or 'Prepared review did not pass') end
    end
end
has(call('0','95','100','yes','yes','02,08,10'),'Missing assigned facades: 09.')
has(call('pt','0','84,9','80','sim','sim','02,08,09'),'ficou abaixo de 85%')
for _,seed in ipairs({'49','50'}) do
    for _,offer in ipairs(data.offers) do
        if tostring(offer.seed)==seed then
            has(call(seed,'85','80','yes','yes',short(offer.target_ids)),'Prepared review passed')
        end
    end
end
for _,ids in ipairs({'00,08,09','02,08,21','02,08,08',',02,08,09','02,,08,09'}) do
    has(call('0','95','100','yes','yes',ids),'Use seed')
end
lines={}
callback(vehicle,'gsafacadeworksheet','0')
callback(nil,'gsafacadeworksheet','0')
assert(#lines==0)
print('GSA_MTA_ORIGINAL_OPTIONAL_FACADE_WORKSHEET_PASS 6 2')
