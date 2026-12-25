local root=assert(arg[1])
for _,name in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle','story_photo_custody'}) do
    dofile(root..'/core/'..name..'.lua')
end
local A,B,J,S,Q=GSA.story_survey,GSA.story_bundle,GSA.codec,GSA.story_photo_custody,GSA.story_images
local function sha(s)
    local n=0
    for i=1,#s do n=(131*n+s:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local function copy(v)return J.decode(J.encode(v)) end
local field=A.new({100,200,10},2,0)
assert(select(2,S.seal(field,sha))=='no_field_evidence')
for i=1,10 do assert(A.capture(field,{100+(i-1)*10,200,10},{0,0,0}).pixel) end
assert(select(2,S.review(field,nil,sha))=='offload_first')
field.protection=assert(S.seal(field,sha))
local first=copy(field.protection)
local r=assert(S.review(field,first,sha))
assert(r.protected_count==10 and r.pending_count==0 and #r.report.feature_ids==10 and not r.report.privacy_redacted)
field.redacted_through=10
assert(S.review(field,first,sha).report.privacy_redacted and first.bytes==field.protection.bytes)
for i=11,20 do assert(A.capture(field,{100+(i-1)*10,200,10},{0,0,0}).pixel) end
field=copy(field)
r=assert(S.review(field,field.protection,sha))
assert(r.protected_count==10 and r.pending_count==10 and #r.report.feature_ids==10 and r.report.privacy_redacted)
field.protection=assert(S.seal(field,sha))
r=assert(S.review(field,field.protection,sha))
assert(r.protected_count==20 and r.pending_count==0 and #r.report.feature_ids==20 and not r.report.privacy_redacted)
field.redacted_through=20
assert(Q.evaluate(S.review(field,field.protection,sha).report).status=='approved')
assert(first.bytes~=field.protection.bytes and first.digest==sha(first.bytes))
local bad=copy(field);bad.exposures[1].velocity[1]=.1
assert(select(2,S.seal(bad,sha))=='invalid_protection')
assert(not S.review(bad,bad.protection,sha))
bad=copy(field);bad.protection.digest=string.rep('0',64)
assert(select(2,S.seal(bad,sha))=='invalid_protection' and not S.review(bad,bad.protection,sha))
bad=copy(field);bad.dimension=3
assert(not S.review(bad,bad.protection,sha))
local legacy=copy(field);legacy.protection=nil
assert(#legacy.exposures==20 and not S.review(legacy,nil,sha))
legacy.protection=assert(S.seal(legacy,sha))
assert(Q.evaluate(S.review(legacy,legacy.protection,sha).report).status=='approved')
-- All supported field slots fit inside the receipt bound; no capture cap changes.
local full=A.new({-123.456789,987.654321,1.23456789},1,2)
for i=1,A.capture_limit do
    local slot=(i-1)%20
    assert(A.capture(full,{-123.456789+slot*10+0.123456789,987.654321+0.23456789,1.23456789+0.3456789},
        {0.000000123456789,-0.00000023456789,0.0000003456789}))
end
full.protection=assert(S.seal(full,sha))
assert(#assert(S.open(full,full.protection,sha)).exposures==A.capture_limit)
print('GSA_MTA_HIST01_PHOTO_CUSTODY_PASS 10 20')
