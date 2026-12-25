GSA={}
for _,m in ipairs({'codec','bus_photo_office_selection'}) do dofile('resources/gsa/core/'..m..'.lua') end
local J,M=GSA.codec,GSA.bus_photo_office_selection
local fh=assert(io.open('tests/fixtures/hist-05-original-office-selection.json','rb'))
local fixture=J.decode(fh:read('*a'));fh:close()
assert(#fixture.cases==6)
for _,case in ipairs(fixture.cases) do
    local before=J.encode(case.input)
    assert(J.encode(assert(M.recipe(case.input)))==J.encode(case.expected),case.case)
    assert(before==J.encode(case.input))
end
assert(select(2,M.recipe({contract_id='HIST-05',prune_rejected=false,artifacts=J.null}))=='invalid_office_snapshot')
local bad=J.decode(J.encode(fixture.cases[1].input));bad.artifacts[1].samples=J.empty_object
assert(select(2,M.recipe(bad))=='invalid_artifact')
local rows={{sample_id='failed',quality_pass=false},{sample_id='good',quality_pass=true},
    {sample_id='good',quality_pass=true}}
assert(J.encode(assert(M.select_sample_ids(rows,false)))=='["failed","good"]')
local selected,why,applied=M.select_sample_ids(rows,true)
assert(why==nil and applied and J.encode(selected)=='["good"]')
local fallback,_,pruned=M.select_sample_ids({rows[1],rows[1]},true)
assert(not pruned and J.encode(fallback)=='["failed"]')
assert(select(2,M.select_sample_ids({{sample_id='bad'}},true))=='invalid_photo')

print('GSA_MTA_ORIGINAL_BUS_OFFICE_SELECTION_PASS 6')
