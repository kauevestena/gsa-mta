local root=assert(arg[1])
for _,name in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle','drainage','drainage_story_custody'}) do
    dofile(root..'/core/'..name..'.lua')
end
local D,J,S=GSA.drainage,GSA.codec,GSA.drainage_story_custody
local function sha(s)
    local n=0
    for i=1,#s do n=(131*n+s:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local function copy(v) return J.decode(J.encode(v)) end
local field=D.new({100,200,10},2,0,'calm')
assert(not S.seal(field,sha))
for i=1,12 do assert(D.capture(field,{100+(i-1)*15-2,200,10},{0,0,0}).ray) end
local r,e=S.review(field,nil,sha)
assert(r==nil and e=='offload_first' and #field.exposures==12)
local first=assert(S.seal(field,sha));field.protection=first
local first_bytes=first.bytes
local result=assert(S.review(field,first,sha))
assert(result.protected_count==12 and result.pending_count==0 and result.report.feature_count==0 and not result.report.privacy_redacted)
field.redacted_through=12
assert(S.review(field,first,sha).report.privacy_redacted and first.bytes==first_bytes)
for i=1,12 do assert(D.capture(field,{100+(i-1)*15+2,200,10},{0,0,0}).ray) end
field=copy(field)
result=assert(S.review(field,field.protection,sha))
assert(result.protected_count==12 and result.pending_count==12 and result.report.feature_count==0)
local opposite=assert(S.seal(field,sha))
assert(first.bytes==first_bytes)
result=assert(S.review(field,opposite,sha))
assert(result.report.feature_count==12 and not result.report.privacy_redacted)
field.redacted_through=24
result=assert(S.review(field,opposite,sha))
assert(D.evaluate(result.report).status=='approved' and result.pending_count==0)
local previous=copy(field);previous.exposures[1].velocity[1]=0.1
assert(not S.review(previous,opposite,sha))
previous=copy(field);previous.anchor[1]=101
assert(not S.review(previous,opposite,sha))
previous=copy(field);previous.dimension=3
assert(not S.review(previous,opposite,sha))
assert(not S.review(field,{bytes=opposite.bytes,digest=string.rep('0',64)},sha))
assert(not S.review(field,{bytes='{}',digest=sha('{}')},sha))
local legacy=copy(field);legacy.protection=nil
assert(#legacy.exposures==24 and not S.review(legacy,nil,sha))
print('GSA_MTA_HIST02_PHOTO_CUSTODY_PASS 12 24')

-- Replaying a filtered capture list would change the legacy count-triggered
-- weather story. Selection occurs only after the original raw observations.
local rainy=D.new({100,200,10},2,0,'ordinary')
assert(D.capture(rainy,{98,200,10},{0,0,0}).ray)
assert(D.capture(rainy,{102,200,10},{0,0,0}).ray)
assert(not D.capture(rainy,{113,200,10},{5,0,0}).ray)
rainy.exposure='short'
assert(D.capture(rainy,{113,200,10},{0,0,0}).ray)
local revision=assert(S.seal(rainy,sha))
rainy.redacted_through=4
local unpruned=assert(S.review(rainy,revision,sha))
assert(unpruned.report.images==4 and unpruned.report.usable_images==3 and unpruned.report.valid_image_fraction==0.75)
assert(D.capture(rainy,{117,200,10},{0,0,0}).ray)
local saved=J.encode(rainy)
local pruned=assert(S.review(rainy,revision,sha,'prune-rejected'))
assert(pruned.report.images==3 and pruned.report.usable_images==3 and pruned.report.valid_image_fraction==1)
assert(J.encode(pruned.selected_indices)=='[1,2,4]' and pruned.pending_count==1 and pruned.protected_count==4)
assert(pruned.report.feature_count==unpruned.report.feature_count and pruned.report.feature_count==1)
assert(pruned.report.checkpoint_count==unpruned.report.checkpoint_count and pruned.report.privacy_redacted)
assert(pruned.frames[3].reason==unpruned.frames[3].reason and pruned.frames[4].ray)
assert(D.evaluate(pruned.report).status~='approved')
assert(J.encode(rainy)==saved and S.review(rainy,revision,sha,'all').report.valid_image_fraction==0.75)
assert(not S.review(rainy,revision,sha,'other'))
local rejected=D.new({100,200,10},2,0,'calm')
assert(not D.capture(rejected,{98,200,10},{50,0,0}).ray)
assert(not D.capture(rejected,{102,200,10},{50,0,0}).ray)
local rejected_review=assert(S.review(rejected,assert(S.seal(rejected,sha)),sha,'prune-rejected'))
assert(rejected_review.report.images==2 and rejected_review.report.usable_images==0 and rejected_review.report.valid_image_fraction==0)
assert(J.encode(rejected_review.selected_indices)=='[1,2]' and D.evaluate(rejected_review.report).status~='approved')
print('GSA_MTA_HIST02_REVIEW_SELECTION_PASS 3 4')
