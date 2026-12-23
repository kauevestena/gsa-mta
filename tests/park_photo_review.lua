local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/park_photo_review.lua')

local f = assert(io.open(fixture, 'rb'))
local spec = GSA.codec.decode(f:read('*a'))
f:close()
local P = GSA.park_photo_review
assert(spec.version == '0.1.0' and spec.template_id == 'PROC-PARQUE'
    and spec.source_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#spec.offers == 4 and #spec.city_review == 6)
for _, ref in ipairs(spec.offers) do
    local a = assert(P.prepared_offer(ref.seed))
    for _, field in ipairs({'seed','id','variant','minimum_platform_level',
        'storage_units','base_coords','base_xp','client_reputation'}) do
        assert(a[field] == ref[field], field)
    end
    assert(table.concat(a.target_ids, ',') == table.concat(ref.target_ids, ','))
    a.target_ids[1] = 'not_a_park_bench'
    assert(P.prepared_offer(ref.seed).target_ids[1] == ref.target_ids[1])
end
for _, seed in ipairs({'0', 2, -1, 0.01, math.huge, 0/0}) do
    assert(P.prepared_offer(seed) == nil)
end
local expected = {
    unselected_bench_does_not_replace_target='all_required_features',
    all_targets_not_enough_without_area='area_coverage',
    image_fraction_fails='valid_image_fraction',
    redaction_fails='privacy_redacted',
    bundle_format_fails='format_valid',
}
for i, evidence in ipairs(spec.city_review) do
    local result = assert(P.review(spec.review_offer_seed, evidence))
    assert(result.approved == evidence.approved, evidence.case)
    local failed = 0
    for rule, ok in pairs(result.checks) do
        if not ok then
            failed = failed+1
            assert(rule == expected[evidence.case], rule)
        end
    end
    assert(failed == (i == 1 and 0 or 1))
    if evidence.case == 'unselected_bench_does_not_replace_target' then
        assert(table.concat(result.missing_ids, ',') == 'park_bench_04')
    else
        assert(#result.missing_ids == 0)
    end
end

local function input(ids)
    return {covered_ids=ids, area_fraction=0.85, valid_fraction=0.80,
        redacted=true, valid_format=true}
end
local wrong = input({'park_bench_02','park_bench_02','park_bench_04','park_bench_07'})
local wrong_review = assert(P.review(0, wrong))
assert(not wrong_review.approved and table.concat(wrong_review.missing_ids) == 'park_bench_01')
local right = input({'park_bench_04','park_bench_01','park_bench_02','park_bench_07'})
assert(P.review(0, right).approved)
-- The same measurements belong to this accepted seed, not another route.
assert(not P.review(1, right).approved)
assert(select(2,P.review(2,right)) == 'unknown_prepared_offer')
for _, bad in ipairs({false, '0.85', 0/0, -0.001, 1.001, math.huge}) do
    local e = input(right.covered_ids)
    e.area_fraction = bad
    assert(select(2,P.review(0,e)) == 'invalid_review_evidence')
end
local e = input({[1]='park_bench_01',[3]='park_bench_04'})
assert(select(2,P.review(0,e)) == 'invalid_review_evidence')
e = input(right.covered_ids)
e.redacted=1
assert(select(2,P.review(0,e)) == 'invalid_review_evidence')
print('GSA_MTA_SHARED_PARK_PHOTO_REVIEW_PASS 4 6')
