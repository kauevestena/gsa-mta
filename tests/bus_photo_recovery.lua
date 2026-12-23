GSA={}
for _,m in ipairs({'codec','bus_photo_offload','bus_photo_batch','bus_photo_recovery'}) do dofile('resources/gsa/core/'..m..'.lua') end
local J,M=GSA.codec,GSA.bus_photo_recovery
local fh=assert(io.open('tests/fixtures/hist-05-original-photo-recovery.json','rb'))
local suite=J.decode(fh:read('*a'));fh:close()
-- Exact Python SHA-256 witnesses of these two literal UTF-8 payloads.
-- In-game the server-owned hash('sha256', bytes) must be supplied.
local witnessed={
    ["{\"camera\":\"São Datum\",\"quality\":false}"]='62f767e319bed152d1247bdb624a908327feffad3af29c09ea5706a46b029c49',
    ["{\"camera\":\"São Datum\",\"quality\":false} "]='c6ea9168617e04977800054e8f399ebbec83c0d3e171bd92d721b17d483c99b0',
}
local function hash(bytes)return witnessed[bytes] end
assert(#suite.cases==13)
for _,case in ipairs(suite.cases) do
    local before=J.encode(case.input)
    local actual=assert(M.project(case.input,hash))
    assert(J.encode(actual)==J.encode(case.expected),case.case)
    assert(J.encode(case.input)==before)
end
local bad=J.decode(J.encode(suite.cases[4].input))
bad.manifest.contract='HIST-06'
assert(select(2,M.project(bad,hash))=='invalid_manifest')
bad=J.decode(J.encode(suite.cases[4].input));bad.entry.payload_text='unknown'
assert(select(2,M.project(bad,hash))=='hash_failed')
assert(M.project(suite.cases[2].input,function()error('unexpected hash without manifest')end).stage=='Buffered')
assert(M.project(suite.cases[6].input,function()error('unexpected hash for digest mismatch')end).stage=='Buffered')
print('GSA_MTA_ORIGINAL_BUS_PHOTO_RECOVERY_PASS 13')
