local root=assert(arg[1])
for _,name in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle','drainage',
    'optional_contract_clock','drainage_receipt'}) do dofile(root..'/core/'..name..'.lua') end
local D,J,C,R=GSA.drainage,GSA.codec,GSA.optional_contract_clock,GSA.drainage_receipt
local function sha(s)
    local n=0
    for i=1,#s do n=(131*n+s:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local function copy(v) return J.decode(J.encode(v)) end
local function assignment(seed)
    local east=seed==7
    local variant=east and 'drainage_east' or 'drainage_west'
    local id=string.format('proc_drenagem_%s_%d',variant,seed)
    return {version=1,career_id='player_test',assignment_id='accepted_'..seed,offer_id=id,
        clock=C.new(1000),field=D.new({100,200,10},2,0,variant,id)}
end
local a=assignment(7)
assert(not R.seal(a,sha))
for _,i in ipairs({7,9,11,12}) do
    for x=-2,2,4 do assert(D.capture(a.field,{100+(i-1)*15+x,200,10},{0,0,0}).ray) end
end
local unredacted=assert(R.seal(a,sha))
a.field.redacted_through=#a.field.exposures
local q,why=R.quote(a,unredacted,sha)
assert(q==nil and why=='review_required')
local exact=assert(R.seal(a,sha))
local receipt=assert(R.quote(a,exact,sha))
assert(receipt.qualified==nil and receipt.elapsed_game_seconds==0 and receipt.credit.coords==320)
local practice=J.encode(a.field)
assert(not R.quote(a,{bytes=practice,digest=sha(practice)},sha))
local other=copy(a); other.career_id='other_player'
assert(not R.verify(other,exact,receipt,sha))
other=copy(a); other.assignment_id='accepted_again'
assert(not R.verify(other,exact,receipt,sha))
other=copy(a); other.field.exposures[1].velocity[1]=0.1
assert(not R.verify(other,exact,receipt,sha))
assert(not R.quote(a,{bytes=exact.bytes,digest=string.rep('0',64)},sha))
local fake=copy(receipt); fake.credit.coords=321
assert(not R.verify(a,exact,fake,sha))
fake=copy(receipt); fake.elapsed_game_seconds=48000
assert(not R.verify(a,exact,fake,sha))
local expired=copy(a)
expired.clock=assert(C.sample(expired.clock,0,720001))
local l,e=R.quote(expired,exact,sha)
assert(l==nil and e=='expired')
local record={assignment=a,protection=exact,receipt=receipt}
assert(R.earned(a.career_id,{record},sha).coords==320)
assert(not R.earned(a.career_id,{record,record},sha))
assert(not R.earned('someone_else',{record},sha))
assert(R.earned(a.career_id,{},sha).coords==0)
local second=assignment(8)
for _,i in ipairs({1,3,4,5}) do
    for x=-2,2,4 do assert(D.capture(second.field,{100+(i-1)*15+x,200,10},{0,0,0}).ray) end
end
second.field.redacted_through=#second.field.exposures
second.clock=assert(C.sample(second.clock,1000,541000))
local western=assert(R.seal(second,sha))
local western_receipt=assert(R.quote(second,western,sha))
assert(western_receipt.elapsed_game_seconds==32400 and western_receipt.credit.coords==304)
local two=R.earned(a.career_id,{record,{assignment=second,protection=western,receipt=western_receipt}},sha)
assert(two.coords==624 and two.city_hall_reputation==6 and two.xp==190)
assert(not R.earned(a.career_id,{[1]=record,[3]=record},sha))
print('GSA_MTA_DRAINAGE_PAID_RECEIPT_PASS')
