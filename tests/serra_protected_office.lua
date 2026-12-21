local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/serra_boundary_pair.lua')
local function read(name)
    local f = assert(io.open(fixture .. '/' .. name .. '.json', 'rb'))
    local result = assert(GSA.codec.decode(f:read('*a')))
    f:close()
    return result
end
local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) == 'number' then return math.abs(a - b) < 1e-9 end
    if type(a) ~= 'table' then return a == b end
    for k, value in pairs(a) do if not same(value, b[k]) then return false end end
    for k, _ in pairs(b) do if a[k] == nil then return false end end
    return true
end
local input, expected = read('inputs'), read('expected')
assert(input.suite == expected.suite and #input.cases == #expected.results and #input.references == 6)
local before = GSA.codec.encode(input)
for i, sample in ipairs(input.cases) do
    assert(sample.id == expected.results[i].id)
    local result = GSA.serra_boundary_pair.prepared_office_review(input, sample)
    assert(same(result, expected.results[i]), sample.id .. ': ' .. GSA.codec.encode(result))
    local reversed = {}
    for k, v in pairs(sample) do reversed[k] = v end
    reversed.protected_batches = {}
    for j = #sample.protected_batches, 1, -1 do
        reversed.protected_batches[#reversed.protected_batches + 1] = sample.protected_batches[j]
    end
    assert(same(GSA.serra_boundary_pair.prepared_office_review(input, reversed), expected.results[i]))
end
assert(GSA.codec.encode(input) == before)
local player, output, command = {}, {}, nil
function isElement(x) return x == player end
function getElementType(x) return x == player and 'player' or nil end
function getPlayerAccount() error('Prepared Office cannot read an account') end
function setAccountData() error('Prepared Office cannot write an account') end
function outputChatBox(line, who)
    assert(who == player and #line < 200)
    output[#output + 1] = line
end
function addCommandHandler(name, f)
    assert(name == 'gsaserrapractice' and command == nil)
    command = f
end
dofile(resource .. '/server/serra_practice.lua')
local lessons = {
    {'pending', '5/6 protected A/B pairs; 5 pass the 3D repeat; 5 confirm', 'still pending'},
    {'protected', '6/6 protected A/B pairs; 6 pass the 3D repeat; 6 confirm', 'No delivery or reward'},
    {'repeat', '6/6 protected A/B pairs; 5 pass the 3D repeat; 5 confirm', 'Reobserve mark 04'},
    {'unconfirmed', '6/6 protected A/B pairs; 6 pass the 3D repeat; 5 confirm', 'below the 1.50 m'}
}
for _, v in ipairs(lessons) do
    output = {}
    command(player, 'gsaserrapractice', 'inventory', v[1])
    assert(#output == 2 and output[1]:find(v[2], 1, true) and output[2]:find(v[3], 1, true))
end
output = {}
command(player, 'gsaserrapractice', 'inventory', 'unknown')
assert(#output == 1 and output[1]:find('Use /gsaserrapractice inventory', 1, true))
command(false, 'gsaserrapractice', 'inventory')
assert(#output == 1)
print('GSA_MTA_SERRA_PROTECTED_OFFICE_PASS 5')
print('GSA_MTA_SERRA_PROTECTED_PRACTICE_PASS 4')
