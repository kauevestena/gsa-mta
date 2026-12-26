local root=assert(arg[1])
for _,name in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle','story_photo_custody'}) do
    dofile(root..'/core/'..name..'.lua')
end
local A,B,J,S=GSA.story_survey,GSA.story_bundle,GSA.codec,GSA.story_photo_custody
local function sha(s)
    local n=0;for i=1,#s do n=(131*n+s:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local function copy(v)return J.decode(J.encode(v))end
local field=A.new({100,200,10},2,0)
for i=1,10 do assert(A.capture(field,{100+(i-1)*10,200,10},{0,0,0}))end
local empty=assert(S.plan_vehicle_loss(A.new({100,200,10},2,0),sha))
assert(empty.lost_count==0 and empty.protected_count==0 and #empty.field.exposures==0)
assert(select(2,S.plan_vehicle_loss({},sha))=='invalid_field')
assert(select(2,S.plan_vehicle_loss(field,nil))=='invalid_field')
field.redacted_through=10
local before=J.encode(field)
local first=assert(S.plan_vehicle_loss(field,sha))
assert(first.lost_count==10 and first.protected_count==0 and #first.field.exposures==0 and first.field.protection==nil and first.field.redacted_through==nil)
assert(J.encode(field)==before)
first.field.anchor[1]=999;assert(field.anchor[1]==100)
field.protection=assert(S.seal(field,sha));field.redacted_through=10
local complete=assert(S.plan_vehicle_loss(field,sha))
assert(complete.lost_count==0 and complete.protected_count==10 and J.encode(complete.field)==J.encode(field))
for i=11,20 do assert(A.capture(field,{100+(i-1)*10,200,10},{0,0,0}))end
field.redacted_through=20
before=J.encode(field)
local plan=assert(S.plan_vehicle_loss(field,sha))
assert(plan.lost_count==10 and plan.protected_count==10 and plan.field.redacted_through==10)
assert(J.encode(field)==before and J.encode(plan.field.protection)==J.encode(field.protection))
local r=assert(S.review(plan.field,plan.field.protection,sha));assert(r.protected_count==10 and r.pending_count==0 and #r.report.feature_ids==10)
local again=assert(S.plan_vehicle_loss(plan.field,sha));assert(again.lost_count==0 and J.encode(again.field)==J.encode(plan.field))
plan.field.protection.bytes='tampered';assert(J.encode(field)==before)
local bad=copy(field);bad.protection.digest=string.rep('0',64);before=J.encode(bad)
assert(select(2,S.plan_vehicle_loss(bad,sha))=='invalid_protection' and J.encode(bad)==before)
bad=copy(field);bad.exposures[1].velocity[1]=.1
assert(select(2,S.plan_vehicle_loss(bad,sha))=='invalid_protection')
bad=copy(field);bad.protection.bytes=bad.protection.bytes..' ';assert(select(2,S.plan_vehicle_loss(bad,sha))=='invalid_protection')
bad=copy(field);bad.anchor[1]=999;assert(select(2,S.plan_vehicle_loss(bad,sha))=='invalid_protection')
print('GSA_MTA_HIST01_VEHICLE_LOSS_PLAN_PASS 10 10')
