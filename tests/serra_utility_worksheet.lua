GSA={}
dofile('resources/gsa/core/codec.lua')
dofile('resources/gsa/core/serra_utility_offers.lua')
local f=assert(io.open('tests/fixtures/proc-energia-offers.json','rb'))
local data=GSA.codec.decode(f:read('*a'));f:close()
assert(data.template_id=='PROC-ENERGIA' and data.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#data.offers==8 and #data.city_examples==8 and data.city_review.absolute_rmse_max_m==4 and data.city_review.requires_protected_input)
local player, vehicle, lines, callback={}, {}, {}, nil
function isElement(v) return v==player or v==vehicle end
function getElementType(v) return v==player and 'player' or 'vehicle' end
function addCommandHandler(name,fn) assert(name=='gsaenergyworksheet' and not callback);callback=fn end
function outputChatBox(text,dst,_,_,_,color)
    assert(dst==player and color==false and #text<190,text)
    lines[#lines+1]=text
end
local function no() error('optional Serra utility worksheet touched a live job or game state') end
getPlayerAccount,getAccountData,setAccountData,givePlayerMoney=no,no,no,no
setTime,getTime,triggerClientEvent,getElementPosition=no,no,no,no
dofile('resources/gsa/server/serra_utility_worksheet.lua')
local function call(...)
    lines={}
    callback(player,'gsaenergyworksheet',...)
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
        has(show,'HIST-09')
        has(show,tostring(offer.storage_units))
        has(show,tostring(offer.minimum_platform_level))
        has(show,'GNSS RTK')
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
        local x=call(lang,tostring(row.seed), tostring(row.position_rmse_m), tostring(row.valid_image_fraction*100),
            boolean(row.protected_input),boolean(row.privacy_redacted),boolean(row.format_valid),short(row.observed_ids))
        if row.approved then has(x,pt and 'Exemplo aprovado' or 'Prepared review passed')
        else has(x,pt and 'Exemplo reprovado' or 'Prepared review did not pass') end
    end
end
has(call('0','0','100','yes','yes','yes','02,05,07'),'Missing assigned poles: 08.')
has(call('pt','0','4,01','80','sim','sim','sim','02,05,08'),'limite de 4 m')
has(call('0','0.1','100','no','yes','yes','02,05,08'),'Protected photos required')
for _,ids in ipairs({'00,02,05','02,05,09','02,05,05',',02,05,08','02,,05,08'}) do
    has(call('0','4','100','yes','yes','yes',ids),'Use seed')
end
for _,v in ipairs({'nan','inf','-1','4.1.0'}) do
    has(call('0',v,'100','yes','yes','yes','02,05,08'),'Use seed')
end
local novel=GSA.serra_utility_offers.generate('18446744073709551615')
has(call('18446744073709551615'),table.concat(novel.ids,', '))
has(call('18446744073709551615','4','80','yes','yes','yes',table.concat(novel.ids,',')),'Prepared review passed')
has(call('18446744073709551616'),'Use seed')
lines={}
callback(vehicle,'gsaenergyworksheet','0')
callback(nil,'gsaenergyworksheet','0')
assert(#lines==0)
print('GSA_MTA_ORIGINAL_SERRA_UTILITY_WORKSHEET_PASS 8 2')
