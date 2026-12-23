-- Prepared original City Board photo offers only. No active job, capture
-- geometry, game clock, account, rewards, or client state is accessed here.
local Park = {}
GSA.park_photo_review = Park

local offers = {
    [0] = {variant='park_calm_inner', storage=10, benches={1,2,4}, coords=295, xp=90},
    [1] = {variant='park_calm_perimeter', storage=12, benches={6,7,8}, coords=295, xp=90},
    [7] = {variant='park_calm_perimeter', storage=12, benches={5,6,7,8}, coords=320, xp=95},
    [8] = {variant='park_calm_inner', storage=10, benches={1,2,3,4}, coords=320, xp=95},
}

function Park.prepared_offer(seed)
    if type(seed) ~= 'number' or seed ~= seed then return nil end
    local prepared = offers[seed]
    if not prepared then return nil end
    local targets = {}
    for i, bench in ipairs(prepared.benches) do
        targets[i] = ('park_bench_%02d'):format(bench)
    end
    return {id=('proc_parque_%s_%d'):format(prepared.variant, seed), seed=seed,
        variant=prepared.variant, target_ids=targets, storage_units=prepared.storage,
        minimum_platform_level=0, base_coords=prepared.coords, base_xp=prepared.xp,
        client_reputation=1}
end

local function fraction(v)
    return type(v) == 'number' and v >= 0.0 and v <= 1.0
end

function Park.review(seed, evidence)
    local offer = Park.prepared_offer(seed)
    if not offer then return nil, 'unknown_prepared_offer' end
    if type(evidence) ~= 'table' or type(evidence.covered_ids) ~= 'table'
        or not fraction(evidence.area_fraction) or not fraction(evidence.valid_fraction)
        or type(evidence.redacted) ~= 'boolean' or type(evidence.valid_format) ~= 'boolean' then
        return nil, 'invalid_review_evidence'
    end
    local covered, count = {}, 0
    for i, id in pairs(evidence.covered_ids) do
        if type(i) ~= 'number' or i%1 ~= 0 or i < 1 or i > #evidence.covered_ids
            or type(id) ~= 'string' or id == '' then
            return nil, 'invalid_review_evidence'
        end
        count = count + 1
        covered[id] = true
    end
    if count ~= #evidence.covered_ids then return nil, 'invalid_review_evidence' end

    local missing = {}
    for _, id in ipairs(offer.target_ids) do
        if not covered[id] then missing[#missing+1] = id end
    end
    local checks = {
        all_required_features = #missing == 0,
        area_coverage = evidence.area_fraction >= 0.85,
        valid_image_fraction = evidence.valid_fraction >= 0.80,
        privacy_redacted = evidence.redacted,
        format_valid = evidence.valid_format,
    }
    return {offer_id=offer.id, missing_ids=missing, checks=checks,
        approved=checks.all_required_features and checks.area_coverage and checks.valid_image_fraction
            and checks.privacy_redacted and checks.format_valid}
end
