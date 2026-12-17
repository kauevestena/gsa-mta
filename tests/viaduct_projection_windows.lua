local root=assert(arg[1])
for _,n in ipairs({'codec','science','calibration','lidar','tunnel_pose','tunnel_slice','tunnel_capture',
        'tunnel_returns','viaduct_field_range','viaduct_capture','viaduct_surfaces','viaduct_returns',
        'viaduct_lidar_slice'}) do dofile(root..'/core/'..n..'.lua') end
local J,V,P,R=GSA.codec,GSA.viaduct_lidar_slice,GSA.tunnel_slice,GSA.viaduct_field_range
local s=assert(GSA.viaduct_capture.record(116,'kombi',{500680,7401200,100},0,0,true,false,GSA.viaduct_returns.sampler()))
local witness=s.returns
s.returns={}
for i=1,1024 do
    local row=J.decode(J.encode(witness[(i-1)%#witness+1]))
    row.range_m=row.range_m+(i%4)*0.001 -- distinct measured order across window boundaries
    row.rain=(i%34==0)
    s.returns[i]=row
end
local expected=V.reconstruct(s)
assert(#expected.samples==1024 and expected.samples[34].spurious_rain)
for _,stride in ipairs({1,7,63,128}) do
    local plan=V.prepare_slice(s)
    assert(plan.tick==s.tick)
    for _,bad in ipairs({0,129,0.5,math.huge,0/0,'128'}) do
        local no,why=plan.step(bad)
        assert(no==nil and why=='invalid_projection_budget')
    end
    local result={}
    while true do
        local pixels,done=plan.step(stride)
        assert(#pixels>0 and #pixels<=stride)
        for _,r in ipairs(pixels) do
            assert(r.id==s.tick*1024+#result and r.rain==nil and r.time_s==s.time_s)
            result[#result+1]=r
        end
        if done then break end
    end
    local after,done=plan.step(128)
    assert(done and #after==0 and J.encode(result)==J.encode(expected.samples))
end
local p=P.prepare_return_projection(s,R.solve(s.viaduct_ranges,s.time_s))
assert(not pcall(p,0,10) and not pcall(p,1,1025) and not pcall(p,1,math.huge)
    and p(1024,1024)[1].id==s.tick*1024+1023)
local bad=J.decode(J.encode(s))
bad.rack_calibrated=false
assert(not pcall(V.prepare_slice,bad))
bad.rack_calibrated=true
bad.viaduct_ranges.corridor='old_tunnel'
assert(not pcall(V.prepare_slice,bad))
print('GSA_MTA_VIADUCT_PROJECTION_WINDOWS_PASS')
