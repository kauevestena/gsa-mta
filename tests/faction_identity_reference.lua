local resource = assert(arg[1])
local fixture = assert(arg[2])
local shared = assert(arg[3])
dofile(resource .. '/core/codec.lua')
local function read(path)
    local f = assert(io.open(path, 'rb'))
    local s = f:read('*a'); f:close(); return s
end
assert(read(resource .. '/meta.xml'):find('<script src="server/faction_identity_reference.lua" type="server" />', 1, true), 'Reference command must be packaged.')
local raw = read(fixture)
assert(raw == read(shared), 'Vendored visual identity differs from pinned shared fixture.')
local card = GSA.codec.decode(raw)
local names = GSA.codec.decode(read(resource .. '/../../tests/fixtures/sao-datum-faction-catalog.json'))
assert(card.scope == 'original_fictional_faction_visual_identity_reference_only' and #card.factions == 5)
local players = {{kind='player'}, {kind='player'}}
local registered, notes = {}, {}
function isElement(p) return type(p)=='table' and p.kind ~= nil end
function getElementType(p) return p.kind end
function addCommandHandler(name, f) assert(not registered[name]); registered[name] = f end
function outputChatBox(line, to, r, g, b, colorCoded)
    assert(to == players[1] or to == players[2], 'Reference was sent beyond requesting player.')
    assert(#line <= 256, 'Chat line too long.')
    notes[#notes+1] = {line=line,to=to,r=r,g=g,b=b,colorCoded=colorCoded}
end
function getAccountData() error('Reference must not read account state') end
function setAccountData() error('Reference must not write account state') end
function triggerClientEvent() error('Reference must not trigger an encounter') end
function createObject() error('Reference must not spawn territory props') end
dofile(resource .. '/server/faction_identity_reference.lua')
local command = assert(registered.gsafactionidentity)
local function contains(line, s) assert(line:find(s,1,true), line .. ' missing ' .. s) end
for i, row in ipairs(card.factions) do
    local name = names.factions[i]
    assert(name.id == row.id and row.emblem.strictly_fictional and not row.emblem.uses_real_world_symbols)
    for _, lang in ipairs({'en','pt'}) do
        local actor = players[lang == 'en' and 1 or 2]
        notes = {}; command(actor, 'gsafactionidentity', row.id, lang)
        assert(#notes == 7)
        for _, note in ipairs(notes) do assert(note.to == actor) end
        contains(notes[1].line, name.name[lang == 'en' and 'en-US' or 'pt-BR'])
        contains(notes[1].line, row.code)
        contains(notes[2].line, row.emblem.primary_hex .. ' / ' .. row.emblem.secondary_hex)
        assert(notes[3].line == row.emblem.primary_hex .. ' [1] ' .. row.emblem.secondary_hex .. ' [2]')
        assert(notes[3].colorCoded == true and notes[3].r == 231 and notes[3].g == 217 and notes[3].b == 176)
        contains(notes[4].line, row.emblem.key)
        contains(notes[5].line, table.concat(row.primary_region_ids, ', '))
        contains(notes[6].line, table.concat(row.narrative_clue_keys, ', '))
        contains(notes[7].line, lang == 'en' and 'No encounter, territory, permission or reward' or 'Não ativa encontros')
    end
end
for _, input in ipairs({{'neighborhood_association','en'}, {'#FFFFFF','en'}, {'cimento','unknown'}, {'cimento','en','extra'}}) do
    notes = {}; command(players[1], 'gsafactionidentity',input[1],input[2],input[3])
    assert(#notes == 1); contains(notes[1].line, 'Usage:')
end
notes = {}; command({}, 'gsafactionidentity','cimento','en'); assert(#notes == 0)
print('GSA_MTA_ORIGINAL_FACTION_IDENTITY_PASS 5 10')
