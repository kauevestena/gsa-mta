local root=assert(arg[1])
for _,name in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle','drainage',
    'optional_contract_clock','drainage_receipt','drainage_career'}) do dofile(root..'/core/'..name..'.lua') end
local D,J,P=GSA.drainage,GSA.codec,GSA.drainage_career
local function sha(s)
    local n=0
    for i=1,#s do n=(131*n+s:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local owner='isolated_new_career'
local state=P.new(owner)
local function restore()
    local encoded=assert(P.encode(state))
    assert(not P.restore(encoded,'target_other_owner',sha))
    local prior
    state,prior=P.restore(encoded,owner,sha)
    assert(state)
    return prior
end
local east='proc_drenagem_drainage_east_7'
local a=assert(P.begin(state,east,{100,200,10},2,0,1000))
assert(not P.begin(state,'proc_drenagem_drainage_west_8',{100,200,10},2,0,1000))
assert(P.sample(state,12,480012)==28800)
assert(P.cancel(state) and not P.cancel(state))
local function collect(a,route,n)
    for j,i in ipairs(route) do
        if j<=n then for x=-2,2,4 do assert(D.capture(a.field,{100+(i-1)*15+x,200,10},{0,0,0}).ray) end end
    end
    a.field.redacted_through=#a.field.exposures
end
local offers={
    {'drainage_east_7',{7,9,11,12}}, {'drainage_west_8',{1,3,4,5}},
    {'drainage_east_21',{7,8,9,10,11,12}}, {'drainage_west_22',{1,2,3,4,5,6}}
}
local ids={}
for k,offer in ipairs(offers) do
    local id='proc_drenagem_'..offer[1]
    ids[k]=id
    local a=assert(P.begin(state,id,{100,200,10},2,0,1000))
    assert(a.assignment_id=='job_'..(k+1))
    assert(not P.settle(state,sha) and not P.protect(state,sha))
    collect(a,offer[2],#offer[2]-1)
    assert(P.protect(state,sha))
    local initial=state.active.protection.bytes
    assert(P.review(state,sha).qc.reason=='missing_features' and not P.settle(state,sha))
    restore()
    a=state.active.assignment
    local last=offer[2][#offer[2]]
    for x=-2,2,4 do assert(D.capture(a.field,{100+(last-1)*15+x,200,10},{0,0,0}).ray) end
    -- Deterministically rejected motion-blurred views bring each protected
    -- set to the original 80% usable threshold, not a perfect commission.
    local mistakes=#offer[2]/2
    for i=1,mistakes do
        local x=100+(last-1)*15+2
        local blurred=assert(D.capture(a.field,{x,200,10},{8,0,0}))
        assert(blurred.reason=='motion_blur' and not blurred.ray)
    end
    a.field.redacted_through=#a.field.exposures
    assert(P.review(state,sha).qc.reason=='missing_features')
    assert(P.protect(state,sha) and state.active.protection.bytes~=initial)
    local yes,repeat_status=P.protect(state,sha)
    assert(yes and repeat_status=='already_protected')
    local review=assert(P.review(state,sha))
    assert(review.qc.status=='approved' and math.abs(review.report.valid_image_fraction-0.80)<1e-12)
    assert(P.sample(state,200,480200)==28800)
    restore()
    assert(P.sample(state,900000,900000)==28800) -- online re-anchor, do not count the gap
    local receipt=assert(P.settle(state,sha))
    assert(receipt.offer_id==id and not P.settle(state,sha))
    assert(not P.begin(state,id,{100,200,10},2,0,1000))
    local previous=receipt.credit.coords
    receipt.credit.coords=999
    assert(state.settled[k].receipt.credit.coords==previous)
    restore()
end
local credit=restore()
assert(credit.coords==1242 and credit.city_hall_reputation==4)
-- Acceptance boundary from the campaign's existing economy: starter and
-- story rewards after existing vehicle purchases leave 1,059; ten
-- threshold-level University receipts contribute another 2,400.
local starter_after_owned_vehicles,university_floor,car_price=1059,2400,4428
assert(starter_after_owned_vehicles+university_floor<car_price)
assert(starter_after_owned_vehicles+university_floor+credit.coords>=car_price)
local damaged=assert(P.encode(state)):gsub('"coords":288','"coords":289',1)
assert(not P.restore(damaged,owner,sha))
print('GSA_MTA_DRAINAGE_CAREER_ATOMIC_RECEIPTS_PASS')
