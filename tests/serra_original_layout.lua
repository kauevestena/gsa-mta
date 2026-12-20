local root, file = assert(arg[1]), assert(arg[2])
dofile(root .. '/core/codec.lua')
dofile(root .. '/core/serra_boundary_pair.lua')
local handle = assert(io.open(file, 'rb'))
local source = assert(GSA.codec.decode(handle:read('*a')))
handle:close()
assert(source.suite == 'hist-09-original-layout/0.1.0')
local sites, pads = GSA.serra_boundary_pair.reference_layout()
assert(#sites == 6 and #source.sites == 6 and #pads == 2 and #source.upload_pad_ground_enu_m == 2)
local function same(a,b)
    assert(type(a) == 'table' and type(b) == 'table' and #a == 3 and #b == 3)
    for i = 1, 3 do assert(math.abs(a[i] - b[i]) < 1e-6) end
end
for i, site in ipairs(sites) do
    local ref = source.sites[i]
    assert(ref.id == site.id)
    same(site.published_prism_enu_m, ref.published_prism_enu_m)
    same(site.station_a_ground_enu_m, ref.station_a_ground_enu_m)
    same(site.station_b_ground_enu_m, ref.station_b_ground_enu_m)
end
for i, pad in ipairs(pads) do same(pad, source.upload_pad_ground_enu_m[i]) end
print('GSA_MTA_SERRA_ORIGINAL_LAYOUT_PASS 20')
