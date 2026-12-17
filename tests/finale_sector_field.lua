local r, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(r .. '/core/codec.lua')
dofile(r .. '/core/finale_sector_geometry.lua')
dofile(r .. '/core/finale_sector_field.lua')
local J, F = GSA.codec, GSA.finale_sector_field

local function read(path)
    local f = assert(io.open(path, 'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local input, truth = read(inputs), read(expected)
assert(input.suite == 'hist-11-sector-field/0.1.0' and truth.suite == input.suite)
assert(#input.collect == 17 and #input.offload == 13)
local methods = {collect=F.collect_sector,offload=F.offload_sector}
for op, select_sector in pairs(methods) do
    local output = {}
    for _, c in ipairs(input[op]) do
        local state = {}
        for k,v in pairs(input.defaults) do
            if v ~= J.null then state[k] = v end
        end
        for k,v in pairs(c) do
            if k ~= 'id' and k ~= 'at' then
                if v == J.null then state[k] = nil else state[k] = v end
            end
        end
        local pos = assert(input.positions_enu_m[c.at])
        local before = J.encode({state=state,pos=pos})
        local sector = select_sector(state,pos)
        assert(truth[op][c.id] ~= nil and (sector or J.null) == truth[op][c.id], op .. ': ' .. c.id)
        assert(J.encode({state=state,pos=pos}) == before, 'field gate mutated pending evidence')
        assert(output[c.id] == nil)
        output[c.id] = sector or J.null
    end
    assert(J.encode(output) == J.encode(truth[op]))
end
assert(not F.collect_sector(nil,{0,0,0}) and not F.offload_sector(nil,{0,0,0}))
print('GSA_MTA_FINALE_SECTOR_FIELD_PASS 30 original field entry decisions')
