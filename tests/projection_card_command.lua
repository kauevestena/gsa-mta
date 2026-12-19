local resource, fixture = assert(arg[1]), assert(arg[2])
local input = assert(io.open(fixture, 'rb'))
dofile(resource .. '/core/codec.lua')
local catalog = GSA.codec.decode(input:read('*a'))
input:close()
assert(catalog.schema_version == '0.1.0' and catalog.scope == 'projection_card_reference_text')
assert(#catalog.cards == 6)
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
    end
end
received = {}
command(false, 'gsaprojection', 'utm')
command(parked, 'gsaprojection', 'utm')
assert(#received == 0)
command(player, 'gsaprojection', 'utm')
assert(received[1] == prefix .. catalog.cards[4].title['en-US'])
for _, args in ipairs({{}, {'unknown'}, {'utm', 'xx'}, {'utm', 'en', 'other'}}) do
    received = {}
    command(player, 'gsaprojection', args[1], args[2], args[3])
    assert(#received == 1 and received[1]:find('/gsaprojection <card> [en|pt]', 1, true))
    for _, card in ipairs(catalog.cards) do
        assert(received[1]:find(card.id:sub(6):gsub('_', '-'), 1, true))
    end
end
print('GSA_MTA_PROJECTION_CARD_COMMAND_PASS')
