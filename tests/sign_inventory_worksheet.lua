GSA = {}
dofile('resources/gsa/core/codec.lua')
local src = assert(io.open('tests/fixtures/proc-placas-offers.json', 'rb'))
local fixture = GSA.codec.decode(src:read('*a')); src:close()
assert(fixture.schema == 'proc-placas-offers/0.1.0' and fixture.template_id == 'PROC-PLACAS')
assert(fixture.source_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #fixture.offers == 6)
assert(fixture.city_review.relative_rmse_max_m == 0.15 and fixture.city_review.valid_image_fraction_min == 0.8)
local player, bystander, vehicle, lines, handler = {}, {}, {}, {}, nil
function isElement(v) return v == player or v == bystander or v == vehicle end
function getElementType(v) return v == vehicle and 'vehicle' or 'player' end
function addCommandHandler(name, cb) assert(name=='gsasignworksheet' and not handler); handler=cb end
function outputChatBox(text, who, r, g, b, color)
    assert(who==player and color==false and #text<190, text)
    lines[#lines+1]=text
end
local function no() error('sign worksheet accessed live state') end
getPlayerAccount,getAccountData,setAccountData,givePlayerMoney=no,no,no,no
getTime,setTime,triggerClientEvent,getElementPosition=no,no,no,no
dofile('resources/gsa/server/sign_inventory_worksheet.lua')
local function call(...)
    lines={}
    handler(player,'gsasignworksheet',...)
    return table.concat(lines,'\n')
end
local function has(text, expected) assert(text:find(expected,1,true), text) end
for _,row in ipairs(fixture.offers) do
    local ids={}
    for i,v in ipairs(row.target_ids) do ids[i]=v:sub(-2) end
    for _,locale in ipairs({'en','pt'}) do
        local pt=locale=='pt'
        local show=call(locale,tostring(row.seed))
        has(show,fixture.title[pt and 'pt-BR' or 'en-US'])
        has(show,table.concat(ids,', '))
        has(show,(pt and 'plataforma: ' or 'platform level: ')..row.minimum_platform_level)
        has(show,('%d Coords / %d XP'):format(row.base_coords,row.base_xp))
        has(show,pt and 'Não abre contrato' or 'No contract starts')
        has(call(locale,tostring(row.seed),pt and '0,15' or '0.15','80',pt and 'sim' or 'yes',
            pt and 'sim' or 'yes',table.concat(ids,',')),pt and 'Exemplo aprovado' or 'Prepared review passed')
    end
end
local fail=call('0','0','100','yes','yes','02,04,06')
has(fail,'Prepared review did not pass');has(fail,'Missing assigned signs: 05.')
fail=call('pt','0','0,151','79,9','não','nao','02,04,05')
for _,why in ipairs({'Exemplo reprovado','acima de 0,15','abaixo de 80','mascaramento','formato'}) do has(fail,why) end
for _,invalid in ipairs({
    {'9'}, {'0','-1','80','yes','yes','02,04,05'},
    {'0','NaN','80','yes','yes','02,04,05'},
    {'0','0.15','101','yes','yes','02,04,05'},
    {'0','0.15','80','bad','yes','02,04,05'},
    {'0','0.15','80','yes','yes','02,02,04,05'},
    {'0','0.15','80','yes','yes','02,13,05'},
    {'0','0.15','80','yes','yes','02,,04,05'},
}) do
    has(call((table.unpack or unpack)(invalid)),'Use seed')
end
lines={}
handler(vehicle,'gsasignworksheet','0')
handler(nil,'gsasignworksheet','0')
assert(#lines==0)
print('GSA_MTA_ORIGINAL_SIGNS_WORKSHEET_PASS 6 2')
