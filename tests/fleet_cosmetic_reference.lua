local root, fixture = assert(arg[1]), assert(arg[2])
dofile(root .. '/core/codec.lua')
local f = assert(io.open(fixture, 'rb'))
local spec = GSA.codec.decode(f:read('*a'))
f:close()
assert(spec.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local humans = {{}, {}}
local vehicle = {}
local command
local log = {}
function addCommandHandler(name, f) assert(not command and name == 'gsafleetlooks'); command = f end
function isElement(x) return x == humans[1] or x == humans[2] or x == vehicle end
function getElementType(x) return x == vehicle and 'vehicle' or 'player' end
function outputChatBox(message, who)
    assert(who == humans[1] or who == humans[2])
    log[#log+1] = {message, who}
end
local function forbidden() error('Catalog touched live state') end
getPlayerAccount, getAccountData, setAccountData = forbidden, forbidden, forbidden
takePlayerMoney, givePlayerMoney, createVehicle, setVehicleColor = forbidden, forbidden, forbidden, forbidden
setTimer, addEventHandler, triggerEvent = forbidden, forbidden, forbidden
dofile(root .. '/server/fleet_cosmetic_reference.lua')
local get = GSA.fleetCosmeticReference.snapshot
local c = get()
assert(#c.entries == 9 and #spec.entries == 9)
for k, id in pairs(spec.defaults) do assert(c.defaults[k] == id) end
for i, row in ipairs(c.entries) do
    for k, v in pairs(row) do assert(v == spec.entries[i][k]) end
    for k, v in pairs(spec.entries[i]) do assert(v == row[k]) end
end
c.entries[8].reference_price_coords, c.defaults.horn = 0, 'new'
assert(get().entries[8].reference_price_coords == 45 and get().defaults.horn == 'horn_standard')
command(nil, 'gsafleetlooks')
command(vehicle, 'gsafleetlooks', 'en')
assert(#log == 0)
command(humans[1], 'gsafleetlooks')
command(humans[2], 'gsafleetlooks', 'PT-BR')
assert(#log == 8)
for i = 1, #log do assert(log[i][2] == humans[i <= 4 and 1 or 2] and #log[i][1] < 250) end
assert(log[1][1]:find('Nothing to buy or equip', 1, true))
assert(log[4][1]:find('Standard (default)', 1, true) and log[4][1]:find('Chicken cackle (45 Coords)', 1, true))
assert(log[5][1]:find('Preços de referência', 1, true))
assert(log[8][1]:find('Padrão (padrão)', 1, true) and log[8][1]:find('Cacarejo (45 Coords)', 1, true))
command(humans[1], 'gsafleetlooks', 'invalid')
command(humans[1], 'gsafleetlooks', 'pt', 'extra')
assert(#log == 10)
for i = 9, 10 do assert(log[i][1]:find('/gsafleetlooks [en|pt]', 1, true)) end
print('GSA_MTA_FLEET_COSMETIC_REFERENCE_PASS 9')
