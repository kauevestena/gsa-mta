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
