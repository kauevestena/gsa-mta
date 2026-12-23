local root=assert(arg[1])
for _,name in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle','signs','signs_story_custody'}) do
    dofile(root..'/core/'..name..'.lua')
end
local A,J,C=GSA.signs,GSA.codec,GSA.signs_story_custody
local function sha(s)
    local n=0
    for i=1,#s do n=(131*n+s:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local function copy(v) return J.decode(J.encode(v)) end
local field=A.new({0,0,0},0,0)
assert(not C.seal(field,sha))
for i=1,12 do assert(A.capture(field,{i*18-3,0,0},{0,0,0}).pixel) end
local first=assert(C.seal(field,sha));field.protection=first
assert(C.review(field,nil,sha)==nil)
for i=1,12 do assert(A.capture(field,{i*18+3,0,0},{0,0,0}).pixel) end
local old=assert(C.review(field,first,sha))
assert(old.report.feature_count==0 and old.pending_count==12 and old.protected_count==12)
local both=assert(C.seal(field,sha));field.protection=both
field.redacted_through=24
assert(C.review(field,both,sha).report.feature_count==12)
for _,i in ipairs({0,13}) do
    for _,offset in ipairs({-3,3}) do assert(A.capture(field,{i*18+offset,0,0},{0,0,0}).pixel) end
end
local pending=assert(C.review(field,both,sha))
assert(pending.report.control_count==0 and pending.pending_count==4)
assert(A.inspect(field).control_count==2)
local complete=assert(C.seal(field,sha))
assert(A.evaluate(C.review(field,complete,sha).report).reason=='privacy_not_redacted')
field.redacted_through=28
local r=assert(C.review(field,complete,sha)).report
assert(A.evaluate(r).status=='approved' and r.images==24 and r.valid_image_fraction==1)
assert(J.encode(r)==J.encode(A.report(field,A.build(field))))
local changed=copy(field);changed.exposures[1].velocity[1]=.1
assert(not C.review(changed,complete,sha))
changed=copy(field);changed.dimension=1
assert(not C.review(changed,complete,sha))
assert(not C.review(field,{bytes=complete.bytes,digest=string.rep('0',64)},sha))
print('GSA_MTA_HIST04_PROTECTED_INPUT_PASS 12 28')
