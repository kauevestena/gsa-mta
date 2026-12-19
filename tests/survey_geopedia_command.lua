local resource = assert(arg[1])
local notes = assert(io.open(assert(arg[2]), 'rb'))
local source = notes:read('*a')
notes:close()
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/science.lua')
local player, parked, chat, handler = {}, {}, {}, nil
function isElement(x) return x == player or x == parked end
function getElementType(x) return x == player and 'player' or 'vehicle' end
function outputChatBox(line, who)
    assert(who == player and #line < 200, line)
    chat[#chat + 1] = line
end
function addCommandHandler(name, fn)
    assert(name == 'gsageopedia' and handler == nil)
    handler = fn
end
function getPlayerAccount() error('Geopédia cannot read player data') end
function setAccountData() error('Geopédia cannot change player data') end
dofile(resource .. '/server/survey_geopedia.lua')

local function command(topic, lang, n)
    chat = {}
    handler(player, 'gsageopedia', topic, lang)
    assert(#chat == n, tostring(topic))
end
local function contains(i, line)
    assert(chat[i]:find(line, 1, true), chat[i])
end
local S = GSA.science
local engine, heights = S.to_engine, S.heights
local observed = {engine = 0, heights = 0}
function S.to_engine(p)
    observed.engine = observed.engine + 1
    return engine(p)
end
function S.heights(p)
    observed.heights = observed.heights + 1
    return heights(p)
end
for _, lang in ipairs({'en','pt-BR'}) do
    command('FRAME',lang,3)
    local title = chat[1]:match('^%[GSA Geopédia%] (.+)$')
    assert(source:find(title,1,true))
    contains(2, 'EPSG')
    contains(3, 'A ')
    contains(3, '[0.0, 0.0, 12.5] m')
    contains(3, '[100.0, 200.0, 12.5] m')
    local frames = observed.engine
    command('heights',lang,4)
    title = chat[1]:match('^%[GSA Geopédia%] (.+)$')
    assert(source:find(title,1,true))
    contains(2,'112.500 m')
    for _, value in ipairs({'10.000','102.500','10.200','102.300'}) do
        contains(3,value)
        assert(source:find(value,1,true))
    end
    contains(4,'0.200 m')
    assert(observed.engine == frames + 2)
    command('checks',lang,3)
    title = chat[1]:match('^%[GSA Geopédia%] (.+)$')
    assert(source:find(title,1,true))
    contains(3,lang == 'en' and 'cannot also count' or 'não pode ser')
end
assert(observed.heights == 4 and observed.engine == 8)
command(nil,nil,1); contains(1, 'frame|heights|checks')
command('frame','es',1); contains(1, '[en|pt]')
command('unknown','en',1); contains(1, '[en|pt]')
chat = {}
handler(false,'gsageopedia','frame')
handler(parked,'gsageopedia','heights')
assert(#chat == 0)
print('GSA_MTA_SURVEY_GEOPEDIA_PASS')
