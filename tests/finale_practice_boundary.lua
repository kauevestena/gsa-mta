local resource = assert(arg[1])
dofile(resource .. '/core/finale_sector_review.lua')
dofile(resource .. '/core/finale_sector_geometry.lua')
dofile(resource .. '/core/finale_sector_office_preparation.lua')
dofile(resource .. '/core/finale_sector_field.lua')
dofile(resource .. '/core/finale_sector_cloud_grid.lua')
dofile(resource .. '/core/finale_sector_cloud_planes.lua')
for _, name in ipairs({'finale_sector_strip_support','finale_sector_pavement_fit',
        'finale_sector_pavement_qc','finale_sector_pavement_replay'}) do
    dofile(resource .. '/core/'..name..'.lua')
end

local chat, handler = {}, nil
local a, b, vehicle = {kind='player'}, {kind='player'}, {kind='vehicle'}
function addCommandHandler(name, callback)
    assert(name == 'gsafinalepractice' and not handler)
    handler = callback
end
function isElement(p) return p == a or p == b or p == vehicle end
function getElementType(p) return p.kind end
function outputChatBox(message, player)
    assert((player == a or player == b) and #message < 256)
    chat[#chat+1] = {message=message, player=player}
end
function getPlayerAccount() error('private drill must not read campaign progress') end
function setAccountData() error('private drill must not write campaign progress') end
dofile(resource .. '/server/finale_practice.lua')
local function run(player, count, ...)
    local n = #chat
    handler(player, 'gsafinalepractice', ...)
    assert(#chat == n+count)
    local messages = {}
    for i = n+1, #chat do
        assert(chat[i].player == player)
        messages[#messages+1] = chat[i].message
    end
    return table.concat(messages, '\n')
end
local function must(text, phrase) assert(text:find(phrase, 1, true), text) end
run(false, 0, 'after')
run(vehicle, 0, 'before')
must(run(a, 3), 'Arnaldo')
must(run(b, 1, 'start'), '[before|after|cloud|profile]')
must(run(a, 1, 'after', 'extra'), '[before|after|cloud|profile]')
local before = run(a, 2, 'before')
local after = run(b, 2, 'after')
local profile = run(b, 2, 'profile')
must(before, 'Protected batches: 4 | sectors uploaded: 3/4 | sectors passing both reviews: 3/4.')
must(before, 'Serra: no protected upload')
must(after, 'Protected batches: 4 | sectors uploaded: 4/4 | sectors passing both reviews: 4/4.')
must(after, 'No payout or campaign completion')
must(profile, 'Protected batches: 4 | sectors uploaded: 4/4 | sectors passing both reviews: 3/4.')
must(profile, 'Serra: point cloud passed, pavement profile did not')
local cloud = run(a, 2, 'cloud')
must(cloud, 'Protected batches: 4 | sectors uploaded: 4/4 | sectors passing both reviews: 3/4.')
must(cloud, 'Waterfront: pavement profile passed, point cloud did not')
assert(run(b, 2, 'cloud') == cloud)
print('GSA_MTA_FINALE_CLOUD_PRACTICE_PASS')
local clustered = run(b, 2, 'grid-clustered')
local even = run(a, 2, 'grid-even')
for _, witness in ipairs({clustered, even}) do
    must(witness, '800 returns over 40 m² | mean 20.0 returns/m²: pass')
end
must(clustered, '2/10 (20%): fail')
must(clustered, 'eight cells are empty')
must(even, '10/10 (100%): pass')
must(even, 'not Office approval')
must(run(a, 1, 'grid-even', 'extra'), 'grid-clustered')
assert(run(a, 2, 'grid-clustered') == clustered and run(b, 2, 'grid-even') == even)
print('GSA_MTA_FINALE_GRID_PRACTICE_PASS')
local thin = run(a, 2, 'grid-thin')
must(thin, '3199 returns over 160 m² | mean 19.99375 returns/m²: fail')
must(thin, '58/64: pass')
must(thin, 'one return short')
assert(run(b, 2, 'grid-thin') == thin)
must(run(a, 1, 'grid-thin', 'extra'), 'grid-thin')
print('GSA_MTA_FINALE_THIN_GRID_PRACTICE_PASS')
local gap = run(a, 4, 'planes', 'gap')
local limit = run(b, 4, 'planes', 'limit')
must(gap, '16 m patch: 2 sample(s), RMSE 0.04999 m: pass')
must(gap, '48 m patch: no samples inside the check box')
must(gap, 'there is no RMSE')
must(limit, '16 m patch: 1 sample(s), RMSE 0.05000 m: pass')
must(limit, '48 m patch: 1 sample(s), RMSE 0.05002 m: above limit')
for _, example in ipairs({gap, limit}) do
    must(example, 'A passing patch cannot cover a failed one')
    must(example, 'no offload, Office approval, or credit')
end
assert(run(b, 4, 'planes', 'gap') == gap and run(a, 4, 'planes', 'limit') == limit)
must(run(a, 1, 'planes'), 'planes gap')
must(run(b, 1, 'planes', 'other'), 'planes limit')
must(run(b, 1, 'planes', 'limit', 'extra'), 'planes limit')
run(vehicle, 0, 'planes', 'gap')
print('GSA_MTA_FINALE_PLANES_PRACTICE_PASS two published Old Center witnesses')
local strip_covered = run(a, 3, 'strip', 'covered')
local strip_wide = run(b, 3, 'strip', 'wide-only')
must(strip_covered, '1024 wide-corridor returns; 61/64 sections covered (95.31%). Pavement passes')
must(strip_covered, '7, 18, and 40 m still need recollection')
must(strip_wide, '1024 wide-corridor returns; 60/64 sections covered (93.75%). Pavement fails')
must(strip_wide, 'the camera is usable and 16 returns remain in the wider corridor')
must(strip_wide, 'none cover the narrow strip')
for _, sample in ipairs({strip_covered, strip_wide}) do
    must(sample, 'no cloud approval, upload, or campaign credit')
end
assert(run(b, 3, 'strip', 'covered') == strip_covered and run(a, 3, 'strip', 'wide-only') == strip_wide)
must(run(a, 1, 'strip'), 'strip covered')
must(run(b, 1, 'strip', 'wide-only', 'extra'), 'strip wide-only')
run(vehicle, 0, 'strip', 'wide-only')
print('GSA_MTA_FINALE_STRIP_PRACTICE_PASS two published pavement replays')


assert(run(a, 2, 'after') == after and run(b, 2, 'before') == before)
print('GSA_MTA_FINALE_PRACTICE_PRIVATE_PASS four uploads do not guarantee four passing sectors')

local edge = run(a, 2, 'pad', '3', '4')
local outside = run(b, 2, 'pad', '3', '4.001')
must(edge, '5.00000000 m in 3D: within the 5 m radius')
must(outside, '5.00080004 m in 3D: outside the 5 m radius')
must(run(a, 2, 'pad', '3', '-4'), 'within the 5 m radius')
must(run(b, 2, 'pad', '5', '0.001'), '5.00000010 m in 3D: outside the 5 m radius')
must(run(a, 2, 'pad', '0', '0'), 'No evidence is recorded, uploaded or credited')
for _, bad in ipairs({{'-3','4'}, {'3','nan'}, {'3','1e3'}, {'3','4.0001'}, {'3'}, {'3','4','extra'}}) do
    must(run(b, 1, 'pad', (table.unpack or unpack)(bad)), 'Horizontal is nonnegative')
end
assert(run(b, 2, 'pad', '3', '4') == edge)
run(vehicle, 0, 'pad', '3', '4')
print('GSA_MTA_FINALE_PAD_POSITION_PRACTICE_PASS')

local reads = {}
local offload_sector = GSA.finale_sector_field.offload_sector
GSA.finale_sector_field.offload_sector = function(state, position)
    local sector = state.first_slice_corridor
    local result = offload_sector(state, position)
    assert(state.pending_lidar_returns == 12 and state.first_slice_corridor == sector)
    reads[#reads+1] = {state=state, position=GSA.finale_sector_geometry.upload_at(position), result=result}
    return result
end
local wrong = run(a, 2, 'other-sector')
local same = run(b, 2, 'same-sector')
must(wrong, 'Port cannot relabel an Old Center batch')
must(same, 'the batch qualifies to request offload')
must(same, 'leaves the returns pending')
assert(reads[1].position == 'final_sector_port' and reads[1].result == nil
    and reads[2].position == 'final_sector_old_center' and reads[2].result == 'final_sector_old_center')
for k, v in pairs(reads[1].state) do assert(reads[2].state[k] == v) end
must(run(a, 1, 'same-sector', 'extra'), '[before|after|cloud|profile]')
assert(#reads == 2 and run(a, 2, 'same-sector') == same)
print('GSA_MTA_FINALE_MATCHING_PAD_PRACTICE_PASS')

local F=GSA.finale_sector_field
assert(not F.delivery_entry(nil))
for _, malformed in ipairs({-1,.25,math.huge,0/0,'0',true}) do
    local may,reason=F.delivery_entry(malformed)
    assert(may==false and reason=='invalid_buffer')
end
local may,right=F.delivery_entry(0)
assert(may==true and right=='review_protected')
local storage,remain=F.delivery_entry(1)
assert(storage==false and remain=='upload_first')
local waiting=run(a,3,'handoff','pending')
local clear=run(b,3,'handoff','cleared')
must(waiting,'all four sectors already have protected uploads')
must(waiting,'12 new Old Center returns are still in the van')
must(waiting,'Office has not run review or settlement')
must(clear,'point cloud and pavement still have to pass')
for _, output in ipairs({waiting,clear}) do must(output,'does not record, upload, approve, or pay') end
assert(run(b,3,'handoff','pending')==waiting and run(a,3,'handoff','cleared')==clear)
must(run(a,1,'handoff'),'handoff pending')
must(run(b,1,'handoff','cleared','extra'),'handoff cleared')
run(false,0,'handoff','pending')
print('GSA_MTA_FINALE_DELIVERY_HANDOFF_PRACTICE_PASS pending returns block official review despite four uploads')
