local resource = assert(arg[1])
GSA = {}
dofile(resource .. '/core/park_photo_review.lua')
local player, bystander, vehicle, messages, handler = {}, {}, {}, {}, nil
function isElement(x) return x==player or x==bystander or x==vehicle end
function getElementType(x) return x==vehicle and 'vehicle' or 'player' end
function addCommandHandler(name, f) assert(name=='gsaparkworksheet' and not handler); handler=f end
function outputChatBox(line, dst) assert(dst==player and #line<200, line); messages[#messages+1]=line end
function getPlayerAccount() error('worksheet read an account') end
function getAccountData() error('worksheet read a save') end
function setAccountData() error('worksheet wrote a save') end
function givePlayerMoney() error('worksheet granted money') end
function triggerClientEvent() error('worksheet changed client state') end
dofile(resource .. '/server/park_photo_worksheet.lua')
local function call(...)
    messages={}
    handler(player,'gsaparkworksheet',...)
    return table.concat(messages,' | ')
end
local function has(text, datum) assert(text:find(datum,1,true),text) end
has(call(), 'Inputs: offer seed')
has(call('pt'), '% imagens válidas')
has(call('0'), '01, 02, 04')
has(call('pt','7'), '05, 06, 07, 08')
has(call('0','85','80','yes','yes','04,01,02'), 'all checks passed')
has(call('pt','0','85,0','80,0','sim','sim','01,02,04'), 'todos os critérios passaram')
has(call('0','99','100','yes','yes','01,02,03'), 'Missing assigned benches: 04')
has(call('0','99','100','yes','yes','01,02,02'), 'Missing assigned benches: 04')
has(call('1','99','100','yes','yes','01,02,04'), 'Missing assigned benches: 06, 07, 08')
local errors = call('0','84.9','79.9','no','no','-')
for _, s in ipairs({'01, 02, 04','below 85%','below 80%','redaction is missing','format is invalid'}) do has(errors,s) end
for _, args in ipairs({
    {'2'}, {'0','nan','80','yes','yes','01,02,04'},
    {'0','101','80','yes','yes','01,02,04'}, {'0','85','80','1','yes','01,02,04'},
    {'0','85','80','yes','yes','01,,02,04'}, {'0','85','80','yes','yes','01,02,04','award'},
    {'0','85','80','yes','yes','1,2,4'}, {'0','85','80','yes','yes','00,02,04'},
}) do has(call((table.unpack or unpack)(args)), 'Use a practice seed') end
messages={}
handler(vehicle,'gsaparkworksheet','0')
handler(nil,'gsaparkworksheet','0')
assert(#messages==0)
print('GSA_MTA_PARK_PHOTO_WORKSHEET_PASS 2')
