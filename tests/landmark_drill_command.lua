local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
local file = assert(io.open(fixture, 'rb'))
local shared = GSA.codec.decode(file:read('*a'))
file:close()
assert(shared.schema_version == '0.1.0' and shared.scope == 'original_prepared_landmark_occupation')
assert(shared.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#shared.cases == 9)
local archive_file = assert(io.open(assert(arg[3]), 'rb'))
local archive = GSA.codec.decode(archive_file:read('*a'))
archive_file:close()
assert(archive.scope == 'original_read_only_articles_not_collectible_awards')
local articles = {}
for _, e in ipairs(archive.entries) do articles[e.related_collectible_id] = e.article end
local previews = 0
local aliases = {'short','first','edge','outside','blocked','locked','stepaway','repeatvisit','other'}
local player, vehicle, messages, command = {}, {}, {}, nil
function isElement(v) return v == player or v == vehicle end
function getElementType(v) return v == player and 'player' or 'vehicle' end
function addCommandHandler(name, handler)
    assert(name == 'gsalandmarkdrill' and command == nil)
    command = handler
end
function outputChatBox(line, who)
    assert(who == player and #line < 200, 'Private player reference only')
    messages[#messages + 1] = line
end
local function forbidden() error('Prepared landmark drill must not touch live state') end
getElementPosition, setElementPosition, getPlayerAccount = forbidden, forbidden, forbidden
setAccountData, givePlayerMoney, setElementData, triggerEvent = forbidden, forbidden, forbidden, forbidden
dofile(resource .. '/server/landmark_drill.lua')

for i, expected in ipairs(shared.cases) do
    local alias = aliases[i]
    local result = assert(GSA.landmarkDrill.read(alias))
    assert(result.id == expected.id and result.landmark_id == expected.landmark_id, alias)
    for axis = 1, 3 do assert(result.offset_enu_m[axis] == expected.offset_enu_m[axis], alias) end
    assert(result.occupation_s == expected.occupation_s and result.blocked == expected.blocked, alias)
    assert(table.concat(result.previously_occupied, ',') == table.concat(expected.previously_occupied, ','), alias)
    for _, k in ipairs({'eligible','duplicate','reward_coords','reason','unlocked_entry'}) do
        local want = expected.expected[k]
        if want == GSA.codec.null then want = nil end
        assert(result[k] == want, alias .. ' ' .. k)
    end
    for _, lang in ipairs({'EN','pt-br'}) do
        messages = {}
        command(player, 'gsalandmarkdrill', alias:upper(), lang)
        assert(#messages == (alias == 'edge' and 4 or 3), alias)
        assert(messages[1]:find(lang == 'EN' and 'No site occupied' or 'Não ocupa marcos',1,true), alias)
        if alias == 'first' or alias == 'other' or alias == 'edge' then
            assert(messages[3]:find('25 Coords',1,true))
        else
            assert(not messages[3]:find('25 Coords',1,true))
        end
        local previous_count = #messages
        messages = {}
        command(player, 'gsalandmarkdrill', alias:upper(), lang, 'history')
        if result.eligible then
            previews = previews + 1
            assert(#messages == previous_count + 5, alias)
            local localized = lang == 'EN' and 'en-US' or 'pt-BR'
            assert(messages[previous_count + 1]:find(lang == 'EN' and 'no live unlock' or 'não desbloqueia',1,true))
            for offset, field in ipairs({'title','example','unit_effect','model_limit'}) do
                assert(messages[previous_count + 1 + offset] == '[GSA Reference] ' .. articles[result.landmark_id][field][localized], alias .. ':' .. field)
            end
        else
            assert(#messages == previous_count, alias .. ' should not preview a rejected occupation')
        end
    end
end
messages = {}
command(nil, 'gsalandmarkdrill', 'first')
command(vehicle, 'gsalandmarkdrill', 'first')
assert(#messages == 0)
for _, args in ipairs({{}, {'unknown'}, {'edge','unknown'}, {'first','en','extra'}}) do
    messages = {}
    command(player, 'gsalandmarkdrill', args[1], args[2], args[3])
    assert(#messages == 1 and messages[1]:find('/gsalandmarkdrill',1,true))
end
messages = {}
command(player, 'gsalandmarkdrill', 'repeatvisit')
assert(messages[3]:find('no second payout',1,true))
print('GSA_MTA_ORIGINAL_LANDMARK_DRILL_PASS 9')
assert(previews == 8)
print('GSA_MTA_ORIGINAL_LANDMARK_HISTORY_PASS 8')
