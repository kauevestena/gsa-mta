local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','contracts','facades'}) do dofile(root..'/core/'..p..'.lua') end
local Q,F,J=GSA.quality,GSA.facades,GSA.codec
local k=F.intrinsics
local pose={origin={500000,7400000,101},heading=0}
local target={500000,7400012,102}
local image=assert(Q.capture(k,pose,target,{0,0,0},{}))
assert(#image.cells==4 and image.blur_px==0)
local missing,reason,blur=Q.capture(k,pose,target,{30,0,0},{})
assert(not missing and reason=='motion_blur' and blur>2)
local box={min={499999.9,7400005,100},max={500000.1,7400006,104}}
missing,reason=Q.capture(k,pose,target,{0,0,0},{box})
assert(not missing and reason=='synthetic_occlusion')
assert(not Q.blocked(pose.origin,target,{{min={500003,7400005,100},max={500004,7400006,104}}}))
local refs={['facade-a']={499997,7400012,102},['facade-b']=target,['facade-c']={500003,7400012,102}}
local s=F.new(true)
local function capture(e,mode)
    local p={origin={e,7400000,101},heading=0}
    for _,id in ipairs(F.ids) do
        local im=assert(Q.capture(k,p,refs[id],{0,0,0},{}))
        assert(F.acquire(s,{id=id..e..mode,feature_id=id,pixel=im.pixel,origin=p.origin,heading=0,
            tick=1,qualified=true,cells=mode=='partial' and {1,2} or im.cells,blur_px=0}))
    end
end
capture(500000,'partial');capture(500004,'partial')
local product=F.process(s)
assert(#product.points==3 and product.area_coverage==0.5 and product.covered_area_m2==6)
assert(F.evaluate(product,refs).reason=='coverage_limit')
capture(500000,'full')
assert(F.process(s).area_coverage==1)
s=F.restore(J.encode(s))
assert(F.deliver(s,refs).status=='approved')
assert(F.deliver(s,refs).status=='already_settled')
local legacy=F.restore(J.encode(F.new()))
assert(not legacy.coverage_required)
print('PASS synthetic area, motion blur, occlusion, deduplication, coverage rejection and recollection')
