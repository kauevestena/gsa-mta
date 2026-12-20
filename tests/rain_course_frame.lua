local source,layout,field=assert(arg[1]),assert(arg[2]),assert(arg[3])
for _,name in ipairs({'codec','rain_reference_layout','rain_field_reference','rain_course_frame'}) do
    dofile(source..'/core/'..name..'.lua')
end
local J,F,L=GSA.codec,GSA.rain_course_frame,GSA.rain_reference_layout
local function read(path)
    local f=assert(io.open(path,'rb'));local out=J.decode(assert(f:read('*a')));assert(f:close());return out
end
local site,ops,want=read(layout),read(field..'/inputs.json'),read(field..'/expected.json')
assert(site.suite=='hist-08-original-layout/0.1.0' and ops.suite=='hist-08-original-field-gate/0.1.0' and want.suite==ops.suite)
assert(ops.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local w,e,n={-100,20,14},{200,20,14},{-100,24,14}
local first=assert(F.new(w,e,n))
local second=assert(F.new({110,2,28.5},{110,302,28.5},{106,2,28.5}))
local oblique=assert(F.new({40,-12,30},{220,228,30},{36.8,-9.6,30}))
assert(not F.new(w,e,{-100,16,14}) and not F.new(e,w,n)) -- mirror and reversed datum
assert(not F.new(w,{199.98,20,14},n) and not F.new(w,{200,20,14.01},n))
assert(not F.new(w,e,{-100,24,14.01}) and not F.new(w,e,{-98,24,14}))
assert(not F.new(w,{math.huge,20,14},n) and not F.new(w,{0/0,20,14},n))
assert(not F.new(w,w,n) and not F.new(w,e,nil))
assert(first.to_world(site.centerline_enu_m[1])[1]==-100 and first.to_world(site.centerline_enu_m[2])[1]==200)
assert(second.to_world(site.centerline_enu_m[2])[1]==110 and second.to_world(site.centerline_enu_m[2])[2]==302)
w[1]=-999 -- input storage is not the effective frame
assert(first.to_world(site.centerline_enu_m[1])[1]==-100)
local function near(a,b)
    assert(a and b and #a==3 and #b==3)
    for k=1,3 do assert(math.abs(a[k]-b[k])<=1e-8,string.format('%d %.12f %.12f',k,a[k],b[k])) end
end
local count=0
for _,frame in ipairs({first,second,oblique}) do
    assert(not frame.to_reference({math.huge,0,0}) and not frame.to_world({0,0,0/0}))
    for _,pad in ipairs(site.upload_pads_enu_m) do near(frame.to_reference(frame.to_world(pad)),pad) end
    for _,control in ipairs(site.check_panels) do
        near(frame.to_reference(frame.to_world(control.center_top_enu_m)),control.center_top_enu_m)
    end
    for _,probe in ipairs(site.lane_probes) do
        local ref=frame.to_reference(frame.to_world(probe.point_enu_m))
        near(ref,probe.point_enu_m)
        assert(L.contains(L.read(),ref)==probe.in_lane,probe.id)
    end
    for _,probe in ipairs(ops.probes) do
        local input=J.decode(J.encode(ops.baseline))
        for k,v in pairs(probe.set) do input[k]=v end
        local target=frame.to_world(input.enu_m)
        input.enu_m={0,0,0} -- native world position is the only projection source
        local before=J.encode(input)
        local field_pass,calibrated=frame.gates(target,input)
        assert(J.encode({field_pass,calibrated})==J.encode(want.gates[probe.id]),probe.id)
        assert(J.encode(input)==before)
        count=count+1
    end
    local a,b=frame.gates(nil,ops.baseline)
    assert(a==false and b==false)
end
assert(count==63 and #site.lane_probes==16)
print('GSA_MTA_RAIN_MODELLED_COURSE_PASS 63')
