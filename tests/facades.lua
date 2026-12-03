local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','facades'}) do dofile(root..'/core/'..p..'.lua') end
local F,J,S=GSA.facades,GSA.codec,GSA.science
local refs={['facade-a']={500000,7400012,102},['facade-b']={500003,7400012,102},['facade-c']={500006,7400012,102}}
local s=F.new()
local function capture(origin,qualified)
    for _,id in ipairs(F.ids) do
        local d=S.sub(refs[id],origin)
        local px=assert(GSA.camera.project(F.intrinsics,{d[1],-d[3],d[2]}))
        assert(F.acquire(s,{id='o'..(#s.observations+1),feature_id=id,pixel=px,origin=origin,tick=1,qualified=qualified}))
    end
end
assert(F.deliver(s,refs).status=='insufficient')
capture({500000,7400000,101},true)
assert(F.deliver(s,refs).status=='insufficient')
local count=#s.observations
local ok,reason=F.acquire(s,s.observations[1]);assert(ok and reason=='duplicate' and #s.observations==count)
local conflict=J.decode(J.encode(s.observations[1]));conflict.pixel[1]=conflict.pixel[1]+1
ok,reason=F.acquire(s,conflict);assert(not ok and reason=='conflicting_id')
capture({500004,7400000,101},true)
local p=F.process(s);assert(#p.points==3 and #p.missing==0)
local q=F.evaluate(p,refs);assert(q.status=='approved' and q.rmse_m<1e-6)
local wrong=J.decode(J.encode(refs));wrong['facade-a'][1]=wrong['facade-a'][1]+1
assert(F.evaluate(p,wrong).reason=='rmse_limit')
s=F.restore(J.encode(s));assert(F.deliver(s,refs).payment==400)
s=F.restore(J.encode(s));assert(F.deliver(s,refs).status=='already_settled' and s.payment==400)
assert(not F.acquire(s,s.observations[1]))
s=F.new();capture({500000,7400000,101},true);capture({500004,7400000,101},true)
capture({500002,7400000,101},false)
assert(F.deliver(s,refs).reason=='image_quality')
print('PASS facade contract: acquisition, duplicate, recollection, QC, settlement, reload, quality rejection')
