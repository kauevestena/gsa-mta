local r, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(r .. '/core/codec.lua')
dofile(r .. '/core/finale_sector_geometry.lua')
dofile(r .. '/core/finale_sector_office_preparation.lua')
local J, G, F = GSA.codec, GSA.finale_sector_geometry, GSA.finale_sector_office_preparation

local function read(path)
    local f = assert(io.open(path, 'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local input, truth = read(inputs), read(expected)
assert(input.suite == 'hist-11-sector-office-preparation/0.1.0' and truth.suite == input.suite)
local before = J.encode(input)
local output = {}
for _, id in ipairs(G.sector_ids()) do
    local prepared = F.prepare(input.protected_batches,id)
    assert(J.encode(prepared) == J.encode(truth.sectors[id]), id)
    output[id] = prepared
end
assert(J.encode(input) == before,'Office preparation mutated the protected inputs')
assert(output.final_sector_port.uploaded and #output.final_sector_port.cloud_input_ids == 0)
assert(not output.final_sector_waterfront.uploaded and #output.final_sector_waterfront.frame_ids == 0)
assert(not pcall(F.prepare,input.protected_batches,'missing'))
print('GSA_MTA_FINALE_SECTOR_OFFICE_PREPARATION_PASS four sectors')
