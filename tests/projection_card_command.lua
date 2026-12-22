local resource, fixture = assert(arg[1]), assert(arg[2])
local input = assert(io.open(fixture, 'rb'))
dofile(resource .. '/core/codec.lua')
local catalog = GSA.codec.decode(input:read('*a'))
input:close()
assert(catalog.schema_version == '0.1.0' and catalog.scope == 'projection_card_reference_text')
assert(#catalog.cards == 6)
local original_input = assert(io.open(assert(arg[3]), 'rb'))
local original = GSA.codec.decode(original_input:read('*a'))
original_input:close()
assert(original.scope == 'original_read_only_articles_not_collectible_awards')
local articles = {}
for _, e in ipairs(original.entries) do articles[e.related_collectible_id] = e.article end
local article_checks = 0
local player, parked, received, command = {}, {}, {}, nil
function isElement(value) return value == player or value == parked end
function getElementType(value) return value == player and 'player' or 'vehicle' end
function outputChatBox(message, recipient)
    assert(recipient == player and #message < 200, message)
    received[#received + 1] = message
end
function addCommandHandler(name, handler)
    assert(name == 'gsaprojection' and command == nil)
    command = handler
end
function getPlayerAccount() error('Reference cards should not read account data') end
function setAccountData() error('Reference cards must not change progression or rewards') end
givePlayerMoney, setElementData, triggerEvent = setAccountData, setAccountData, setAccountData
dofile(resource .. '/server/projection_cards.lua')
local prefix = '[GSA Reference] '
for _, card in ipairs(catalog.cards) do
    local alias = card.id:sub(6):gsub('_', '-')
    for _, locale in ipairs({{'en-US', 'EN'}, {'pt-BR', 'pt-br'}}) do
        received = {}
        command(player, 'gsaprojection', alias:upper(), locale[2])
        assert(#received == 3, alias)
        for i, field in ipairs({'title', 'application', 'distortion'}) do
            local expected = prefix .. card[field][locale[1]]
            assert(received[i] == expected, expected)
        end
        received = {}
        command(player, 'gsaprojection', alias:upper(), locale[2], 'article')
        assert(#received == 5, alias)
        assert(received[1]:find(locale[1] == 'en-US' and 'does not award' or 'não concede', 1, true))
        for i, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
            assert(received[i + 1] == prefix .. articles[card.id][field][locale[1]], alias .. ':' .. field)
        end
        article_checks = article_checks + 1
    end
end
received = {}
command(false, 'gsaprojection', 'utm')
command(parked, 'gsaprojection', 'utm')
assert(#received == 0)
command(player, 'gsaprojection', 'utm')
assert(received[1] == prefix .. catalog.cards[4].title['en-US'])
for _, args in ipairs({{}, {'unknown'}, {'utm', 'xx'}, {'utm', 'en', 'other'}, {'utm', 'en', 'article', 'extra'}}) do
    received = {}
    command(player, 'gsaprojection', args[1], args[2], args[3], args[4])
    assert(#received == 1 and received[1]:find('/gsaprojection <card> [en|pt]', 1, true))
    for _, card in ipairs(catalog.cards) do
        assert(received[1]:find(card.id:sub(6):gsub('_', '-'), 1, true))
    end
end
print('GSA_MTA_PROJECTION_CARD_COMMAND_PASS')
assert(article_checks == 12)
print('GSA_MTA_PROJECTION_ORIGINAL_ARTICLES_PASS 12')
