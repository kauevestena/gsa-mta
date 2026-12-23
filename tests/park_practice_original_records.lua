-- Run the original's quick-start witnesses against the actual MTA practice
-- reducer, with fresh private memory slots for each case. City entries are
-- deliberately not passed to the practice reducer: that would submit them
-- to a different record table than the original used.
dofile('resources/gsa/core/codec.lua')
dofile('resources/gsa/core/park_practice_records.lua')
local Records=GSA.park_practice_records
local file=assert(io.open('tests/fixtures/park-sprint-records.json','rb'))
local suite=GSA.codec.decode(file:read('*a'))
file:close()
assert(suite.suite=='park-sprint-records/0.1.0')
assert(suite.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#suite.cases==7)
local ids, quick, city = {}, 0, 0
for _,c in ipairs(suite.cases) do
    assert(not ids[c.id]); ids[c.id]=true
    if c.entry=='quick_start' then
        assert(c.platform=='bicycle' and c.expected.reward_coords==0, c.id)
        local slots,writes={bicycle={},handcart={}},0
        for mode,t in pairs(c.before) do
            slots[mode][1]=('gsa-park-practice/1\n%s\n%.17g\nend\n'):format(mode,t)
        end
        local function read(mode,slot) return slots[mode][slot] end
        local function write(mode,slot,packet)
            assert(mode==c.platform, c.id..': different platform write')
            slots[mode][slot]=packet
            writes=writes+1
            return true
        end
        local practice=Records.new(read,write)
        for mode,t in pairs(c.before) do assert(practice.best(mode)==t,c.id) end
        local finished=c.outcome=='finished'
        assert(finished or c.outcome=='unsteady',c.id)
        local result=practice.submit(c.platform,{state=c.outcome,gate=5,seconds=c.seconds,
            samples=100,stable=finished and 95 or 94,medal=finished and 'gold' or 'none'})
        assert(result.improved==c.expected.new_best,c.id)
        assert(result.saved==c.expected.new_best,c.id)
        assert(result.best==c.expected.best[c.platform],c.id)
        assert(writes==(c.expected.new_best and 1 or 0),c.id)
        assert(result.reward_coords==nil,c.id)
        local reopened=Records.new(read,write)
        for _,mode in ipairs({'bicycle','handcart'}) do
            assert(reopened.best(mode)==c.expected.best[mode],c.id..': '..mode)
        end
        quick=quick+1
    else
        assert(c.entry=='city',c.id)
        city=city+1
    end
end
assert(quick==3 and city==4)
assert(ids['quick-start-record-does-not-pay'] and ids['a-tie-is-not-a-new-record']
    and ids['unfinished-faster-time-does-not-count'])
print('GSA_MTA_ORIGINAL_PARK_QUICK_START_RECORDS_PASS 3')
