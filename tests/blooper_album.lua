local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
local f = assert(io.open(fixture, 'rb'))
local spec = GSA.codec.decode(f:read('*a'))
f:close()
assert(spec.schema_version == '0.1.0' and spec.scope == 'original_prepared_blooper_album_membership'
    and spec.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and spec.capacity == 30)
local function forbidden() error('Prepared album membership cannot access live data') end
fileOpen, fileCreate, getPlayerAccount, setAccountData = forbidden, forbidden, forbidden, forbidden
createPickup, triggerEvent, outputChatBox, addCommandHandler = forbidden, forbidden, forbidden, forbidden
dofile(resource .. '/core/blooper_album.lua')
local album = GSA.blooperAlbum
local current = assert(album.restore(spec.initial))
for _, step in ipairs(spec.steps) do
    local before = GSA.codec.encode(current)
    local result
    if step.op == 'restore' then
        result = {entries = assert(album.restore(GSA.codec.decode(before)))}
    else
        local task = {op = step.op, entry_id = step.entry_id,
            confirm = step.confirm, replace_id = step.replace_id, prepared_masked = step.op == 'add'}
        result = assert(album.apply(current, task))
    end
    local entries = result.entries
    assert(entries ~= current and GSA.codec.encode(current) == before, 'Caller order mutated')
    result.count, result.first, result.last, result.position_12 = #entries, entries[1], entries[#entries], entries[12]
    for k, want in pairs(step.expected) do
        local got = result[k]
        if k == 'entries' then
            assert(GSA.codec.encode(got) == GSA.codec.encode(want), step.id .. ': order')
        else
            assert(got == want, step.id .. ': ' .. k)
        end
    end
    for k in pairs(result) do assert(step.expected[k] ~= nil, step.id .. ': unexpected ' .. k) end
    current = entries
end
assert(#spec.steps == 11)
assert(not album.apply(current, {op='add', entry_id='raw', prepared_masked=false}))
assert(not album.apply(current, {op='add', entry_id='   ', prepared_masked=true}))
assert(not album.restore({[2]='lost-first'}))
assert(not album.restore({'same','same'}))
assert(not album.restore({[31]='too-far'}))
print('GSA_MTA_ORIGINAL_BLOOPER_ALBUM_PASS 11')
