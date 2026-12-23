local root=assert(arg[1])
for _,name in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle','sidewalk','sidewalk_story_custody'}) do
    dofile(root..'/core/'..name..'.lua')
end
local W,J,C=GSA.sidewalk,GSA.codec,GSA.sidewalk_story_custody
local function sha(s)
    local n=0
    for i=1,#s do n=(131*n+s:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local function copy(v) return J.decode(J.encode(v)) end
local field=W.new({0,0,0},0,0)
assert(not C.seal(field,sha))
for i=1,8 do assert(W.capture(field,{i*25-2,0,0},{0,0,0}).pixel) end
local first=assert(C.seal(field,sha));field.protection=first
assert(C.review(field,nil,sha)==nil)
for i=1,8 do assert(W.capture(field,{i*25-2,2,0},{0,0,0}).pixel) end
local review=assert(C.review(field,first,sha))
assert(review.report.feature_count==0 and review.pending_count==8 and review.protected_count==8)
local both=assert(C.seal(field,sha));field.protection=both
field.redacted_through=16
review=assert(C.review(field,both,sha))
assert(review.report.feature_count==8 and review.report.control_count==0
    and review.report.relative_rmse_m>.20 and W.evaluate(review.report).reason=='relative_rmse')
assert(W.capture(field,{-2,0,0},{0,0,0}).pixel)
assert(W.capture(field,{-2,2,0},{0,0,0}).pixel)
assert(W.inspect(field).control_count==2 and W.inspect(field).relative_rmse_m<.20)
review=assert(C.review(field,both,sha))
assert(review.pending_count==2 and review.report.control_count==0 and review.report.relative_rmse_m>.20)
local corrected=assert(C.seal(field,sha))
assert(C.review(field,corrected,sha).report.control_count==2)
assert(W.evaluate(C.review(field,corrected,sha).report).reason=='privacy_not_redacted')
field.redacted_through=18
assert(W.evaluate(C.review(field,corrected,sha).report).status=='approved')
assert(both.bytes==field.protection.bytes)
local altered=copy(field);altered.anchor[1]=1
assert(not C.review(altered,corrected,sha))
altered=copy(field);altered.exposures[1].velocity[1]=0.1
assert(not C.review(altered,corrected,sha))
assert(not C.review(field,{bytes=corrected.bytes,digest=string.rep('0',64)},sha))
-- optional commissions are tested separately; this adapter never accepts an offer id.
print('GSA_MTA_HIST03_PROTECTED_CONTROL_PASS 8 18')
