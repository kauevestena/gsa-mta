local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','facades'}) do dofile(root..'/core/'..p..'.lua') end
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


-- Restore a real v1-shaped session. The first view predates camera metadata.
s=F.new()
capture({500000,7400000,101},true)
local legacy=J.decode(J.encode(s))
legacy.schema_version,legacy.lens=1,nil
s=F.restore(J.encode(legacy))
assert(s.lens==F.standard and s.observations[1].camera==nil)
local wide=F.lenses[F.wide].intrinsics
local origin={500004,7400000,101}
local meta={calibration_id=F.wide,sample_ms=1234,platform='handheld',pose_source='ideal',exposure_s=1/125}
for _,id in ipairs(F.ids) do
    local delta=S.sub(refs[id],origin)
    local pixel=assert(GSA.camera.project(wide,{delta[1],-delta[3],delta[2]}))
    assert(F.acquire(s,{id='wide-'..id,feature_id=id,pixel=pixel,origin=origin,
        heading=0,tick=74,qualified=true,camera=meta}))
end
meta.sample_ms=555 -- acquisition has custody of the recorded values
local mixed=F.restore(J.encode(s))
assert(mixed.observations[4].camera.sample_ms==1234)
assert(mixed.observations[1].camera==nil)
for _,selection in ipairs({F.standard,F.wide}) do
    mixed.lens=selection
    local qc=F.evaluate(F.process(mixed),refs)
    assert(qc.status=='approved' and qc.rmse_m<1e-6)
end
local recorded=mixed.observations[4]
ok,reason=F.acquire(mixed,recorded)
assert(ok and reason=='duplicate')
local altered=J.decode(J.encode(recorded))
altered.camera.calibration_id=F.standard
ok,reason=F.acquire(mixed,altered)
assert(not ok and reason=='conflicting_id')
altered.camera.calibration_id='unknown-v5'
ok,reason=F.acquire(mixed,altered)
assert(not ok and reason=='invalid_camera_record')
mixed.lens='unknown-v5'
assert(not pcall(F.restore,J.encode(mixed)))
print('PASS calibration custody: mixed legacy/wide triangulation, immutable metadata, duplicate IDs and invalid revision')

-- Schema 2 already held per-exposure calibration with a planar heading.
local oldLensSave=J.decode(J.encode(s))
oldLensSave.schema_version=2
local oldLens=F.restore(J.encode(oldLensSave))
assert(oldLens.observations[4].camera.calibration_id==F.wide)
assert(F.evaluate(F.process(oldLens),refs).rmse_m<1e-6)
local bad=J.decode(J.encode(oldLens.observations[4]))
bad.camera_to_enu_xyzw={0,0,0,1}
assert(select(2,F.acquire(oldLens,bad))=='invalid_camera_attitude') -- conflicting heading
bad.heading=nil
bad.camera_to_enu_xyzw={0,0,0,0}
assert(select(2,F.acquire(oldLens,bad))=='invalid_camera_attitude')
print('PASS v2 heading and lens replay; invalid or ambiguous attitude rejected')

-- Per-feature triangulation diagnostics distinguish missing views, short baseline,
-- low convergence angle, ray misclosure, behind-ray, and reconstructed features.
local diag=F.new()
local emptyDiag=F.process(diag).diagnostics
assert(emptyDiag['facade-a']=='no_views' and emptyDiag['facade-b']=='no_views' and emptyDiag['facade-c']=='no_views')
local function acquireSingle(session,id,origin,pixelOffset)
    local d=S.sub(refs[id],origin)
    local px=assert(GSA.camera.project(F.intrinsics,{d[1],-d[3],d[2]}))
    if pixelOffset then px={px[1]+pixelOffset[1],px[2]+pixelOffset[2]} end
    assert(F.acquire(session,{id='d'..(#session.observations+1),feature_id=id,pixel=px,origin=origin,tick=#session.observations+1,qualified=true}))
end
acquireSingle(diag,'facade-a',{500000,7400000,101})
assert(F.process(diag).diagnostics['facade-a']=='single_view')
acquireSingle(diag,'facade-a',{500000.5,7400000,101}) -- 0.5 m baseline < 1 m
assert(F.process(diag).diagnostics['facade-a']=='short_baseline')
-- Collinear approach along north has >=1 m baseline but 0 deg convergence on facade-a.
local col=F.new()
acquireSingle(col,'facade-a',{500000,7400000,101})
acquireSingle(col,'facade-a',{500000,7400006,101})
assert(F.process(col).diagnostics['facade-a']=='insufficient_parallax')
-- Vertical pixel perturbation creates skew rays with >0.10 m ray separation.
local skew=F.new()
acquireSingle(skew,'facade-b',{500000,7400000,101})
acquireSingle(skew,'facade-b',{500004,7400000,101},{0,8})
assert(F.process(skew).diagnostics['facade-b']=='ray_separation')
acquireSingle(skew,'facade-b',{500006,7400000,101})
assert(F.process(skew).diagnostics['facade-b']=='reconstructed')
print('PASS per-feature triangulation diagnostics: no_views, single_view, short_baseline, insufficient_parallax, ray_separation, reconstructed')

-- gnss_imu pose source custody, mixed-mode triangulation, restore and unknown source rejection.
local gnss=F.new(true)
assert(gnss.pose_source=='ideal')
gnss.pose_source='gnss_imu'
local metaIdeal={calibration_id=F.standard,sample_ms=100,platform='car',pose_source='ideal',exposure_s=1/125}
local metaImu={calibration_id=F.standard,sample_ms=600,platform='car',pose_source='gnss_imu',exposure_s=1/125}
for i,origin in ipairs({{500000,7400000,101},{500004,7400000,101}}) do
    for _,id in ipairs(F.ids) do
        local d=S.sub(refs[id],origin)
        local px=assert(GSA.camera.project(F.intrinsics,{d[1],-d[3],d[2]}))
        assert(F.acquire(gnss,{
            id='p'..i..id,feature_id=id,pixel=px,origin=origin,heading=0,
            tick=i*30,qualified=true,cells={1,2,3,4},blur_px=0,
            camera=(i==1 and metaIdeal or metaImu)
        }))
    end
end
local restoredGnss=F.restore(J.encode(gnss))
assert(restoredGnss.pose_source=='gnss_imu')
assert(restoredGnss.observations[1].camera.pose_source=='ideal')
assert(restoredGnss.observations[4].camera.pose_source=='gnss_imu')
assert(F.deliver(restoredGnss,refs).status=='approved')
local badPose=J.decode(J.encode(restoredGnss.observations[4]))
badPose.id='bad-pose'
badPose.camera.pose_source='oracle_truth'
assert(select(2,F.acquire(F.new(),badPose))=='invalid_camera_record')
restoredGnss.pose_source='oracle_truth'
assert(not pcall(F.restore,J.encode(restoredGnss)))
print('PASS pose_source custody: ideal/gnss_imu persistence, mixed triangulation and invalid source rejection')
