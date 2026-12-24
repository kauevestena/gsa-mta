local root,filename=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_dgnss_rover_gates.lua')
local R,J=GSA.originalDgnssRoverGates,GSA.codec
local f=assert(io.open(filename,'rb'));local d=J.decode(f:read('*a'));f:close()
assert(d.scope=='original_core_postprocessed_dgnss_rover_gate_reference')
assert(d.source.revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.constants.default_max_baseline_m==10000 and d.constants.spatial_decorrelation_m_per_km==0.02)
assert(d.constants.default_max_staleness_s==2)
assert(d.base_interpolation_available_scope=='explicit_prepared_input_not_an_interpolation_algorithm')
assert(#d.cases==12)
local mark=d.prepared_mark
local markBefore=J.encode(mark)
for _,c in ipairs(d.cases) do
    local before=J.encode(c)
    local q=assert(R.preparedGate(mark,mark.mark_id,c),c.id)
    for k,v in pairs(c.expected) do
        if k=='baseline_m' or k=='residual_sigma_m' then assert(math.abs(q[k]-v)<1e-8,c.id..':'..k)
        else assert(q[k]==v,c.id..':'..k) end
    end
    for k in pairs(q) do assert(c.expected[k]~=nil) end
    q.differential_applied=not q.differential_applied
    assert(R.preparedGate(mark,mark.mark_id,c).differential_applied==c.expected.differential_applied)
    assert(J.encode(c)==before and J.encode(mark)==markBefore)
end
local e=d.zero_horizontal_correction
assert(e.residual_sigma_m==0)
local before=J.encode(e)
local c=assert(R.zeroHorizontalExample(mark.known_enu,e.measured_rover_enu,e.base_correction_enu))
for i=1,3 do assert(math.abs(c[i]-e.expected_corrected_enu[i])<1e-8) end
c[1]=0
assert(math.abs(R.zeroHorizontalExample(mark.known_enu,e.measured_rover_enu,e.base_correction_enu)[1]-e.expected_corrected_enu[1])<1e-8)
assert(J.encode(e)==before)
local mismatch=d.mark_identity_mismatch
assert(mismatch.expected=='ArgumentException_before_rover_availability')
local q,reason=R.preparedGate(mark,mismatch.log_mark_id,nil)
assert(q==nil and reason=='mark_id_mismatch')
local function changed(c,k,v)
    local copy={};for key,value in pairs(c) do copy[key]=value end;copy[k]=v;return copy
end
for _,pair in ipairs({{'timestamp_s',0/0},{'rover_available',1},{'rover_position_present','true'},
    {'base_interpolation_available',1},{'measured_offset_from_known_base_enu',{math.huge,0,0}},
    {'measured_offset_from_known_base_enu',{1e308,0,0}}}) do
    assert(R.preparedGate(mark,mark.mark_id,changed(d.cases[1],pair[1],pair[2]))==nil,pair[1])
end
assert(R.zeroHorizontalExample({1,2,3},{2,2,3},{0,0,0})==nil)
assert(R.zeroHorizontalExample({1,2,3},{1,2,3},{0,0,math.huge})==nil)
assert(GSA.ledger==nil and GSA.progression==nil and GSA.gnss==nil)
for k in pairs(R) do assert(k=='preparedGate' or k=='zeroHorizontalExample') end
print('GSA_MTA_ORIGINAL_DGNSS_ROVER_GATES_PASS 12 1 1')
