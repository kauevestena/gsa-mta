local root=assert(arg[1])
for _,m in ipairs({'codec','science','calibration','lidar','navigation','tunnel_pose','tunnel_slice',
    'tunnel_capture','port_works_geometry','port_works_range','port_works_slice','port_works_surfaces',
    'port_works_capture','port_works_review'}) do dofile(root..'/core/'..m..'.lua') end
local C,W,P,S=GSA.port_works_capture,GSA.port_works_surfaces,GSA.port_works_slice,GSA.tunnel_capture
local q=math.sqrt(.5)
local pose={500270,7401360,100}
local physical={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,q,0,q},time_offset_s=0}
local estimate={lever_arm_body_m={0,0,2.4},sensor_to_body_xyzw={0,q,0,q},time_offset_s=0}
local rack={calibrated=true,physical=physical,estimate=estimate}
local seen,panels=0,0
local function sample(origin,dir,nominal,limit,sigma,rain,channel,index,time)
    assert(origin[1]==pose[1] and origin[2]==pose[2] and origin[3]==102)
    assert(nominal==50 and limit==6 and sigma==.02 and not rain and channel==0 and time==123/60)
    seen=seen+1
    assert(index==S.sweep('lidar-bench',123)[seen].azimuth_index)
    local hit=W.cast(origin,dir,limit)
    if not hit then return {} end
    if hit.surface_id=='WorksPanel_south' then panels=panels+1 end
    return {{range_m=hit.distance_m,intensity=.6,number=1,total=1,rain=false,hit=hit}}
end
local slice=assert(C.record(123,pose,0,rack,false,sample))
assert(seen==#S.sweep('lidar-bench',123) and panels>0)
assert(slice.profile_id=='lidar-bench' and slice.tunnel_ranges==nil and slice.position==nil
    and slice.mount.lever_arm_body_m[3]==2.4 and slice.returns[1].hit==nil)
estimate.lever_arm_body_m[3]=4.0
assert(slice.mount.lever_arm_body_m[3]==2.4,'capture mount must not follow the later rack')
local replay=P.reconstruct(slice)
local panel_up=99.575+.04+.4
local recorded_plate=0
for _,point in ipairs(replay.samples) do
    if math.abs(point.up-panel_up)<.012 then recorded_plate=recorded_plate+1 end
end
assert(recorded_plate==panels)
local function only_edges(_,_,nominal,limit,_,rain)
    assert(nominal==50 and limit==6 and rain)
    return {{range_m=6.00001,intensity=.1,number=1,total=2,rain=true},
        {range_m=6,intensity=.2,number=2,total=2,rain=false}}
end
local wet=assert(C.record(123,pose,0,rack,true,only_edges))
assert(#wet.returns==seen)
for _,r in ipairs(wet.returns) do assert(r.range_m==6 and r.number==2 and r.total==2 and not r.rain) end
local blank=function() return {} end
assert(C.record(123,pose,0,rack,false,blank)==nil)
assert(C.record(123,{500270,7401364,100},0,rack,false,function() error('outside lane') end)==nil)
rack.calibrated=false
local invalid=assert(C.record(123,pose,0,rack,true,only_edges))
assert(not pcall(P.reconstruct,invalid))
print('GSA_MTA_PORT_WORKS_CAPTURE_PASS L4 slice, exact cutoff, measured-only replay')

-- Synthetic protected snapshots: a vehicle-only slice is not in the input.
-- Office accepts measured points from both normal and field-pad transfers.
local O=GSA.port_works_review
local function collect(batches) return assert(O.collect_protected_returns(batches)) end
rack.calibrated=true
local office_slice=assert(C.record(125,pose,0,rack,true,only_edges))
local second_field_slice=assert(C.record(124,pose,0,rack,true,only_edges))
local office={id='office',slices={office_slice}}
local foreign={rack_calibrated=true,worksite_ranges={corridor='port_tunnel'}}
local invalid_rack={rack_calibrated=false,worksite_ranges=slice.worksite_ranges}
local mixed={id='pad-zero',field_pad=0,slices={foreign,invalid_rack,second_field_slice,slice}}
local not_qualifying={id='pad-one-foreign',field_pad=1,slices={foreign}}
local before=GSA.codec.encode({office,mixed,not_qualifying})
local empty=collect({})
assert(#empty.samples==0 and #empty.batch_ids==0 and empty.qualifying_field_uploads==0)
local office_result=collect({office})
assert(#office_result.samples==#office_slice.returns and office_result.qualifying_field_uploads==0)
local joined=collect({office,mixed,not_qualifying})
assert(table.concat(joined.batch_ids,',')=='office,pad-zero,pad-one-foreign')
assert(joined.qualifying_field_uploads==1 and #joined.samples==#replay.samples+#office_slice.returns+#second_field_slice.returns)
for i, point in ipairs(replay.samples) do
    assert(GSA.codec.encode(joined.samples[i])==GSA.codec.encode(point))
end
for i, point in ipairs(P.reconstruct(second_field_slice).samples) do
    assert(GSA.codec.encode(joined.samples[i+#replay.samples])==GSA.codec.encode(point))
end
for i, point in ipairs(P.reconstruct(office_slice).samples) do
    assert(GSA.codec.encode(joined.samples[i+#replay.samples+#second_field_slice.returns])==GSA.codec.encode(point))
end
assert(GSA.codec.encode({office,mixed,not_qualifying})==before)
local malformed={rack_calibrated=true,worksite_ranges=slice.worksite_ranges}
local none, reason=O.collect_protected_returns({office,{id='bad',field_pad=0,slices={malformed}}})
assert(none==nil and reason=='invalid_worksite_slice')
assert(O.collect_protected_returns({office,office})==nil)
print('GSA_MTA_PORT_WORKS_PROTECTED_RETURNS_PASS measured mixed-custody Office inputs')

local reviewed=assert(O.office_input({office,mixed,not_qualifying}))
-- The dry replay contains worksite road points. The subsequent two wet
-- synthetic controls use .2 response and sit below the Office cutoff.
assert(#reviewed.samples>0 and #reviewed.samples<=#replay.samples)
assert(reviewed.qualifying_field_uploads==1 and #reviewed.batch_ids==3)
for _, point in ipairs(reviewed.samples) do
    assert(point.time_s==slice.time_s and point.intensity==.6)
    assert(math.abs(point.up-99.575)<=.4+1e-12)
end
assert(#assert(O.office_input({office})).samples==0)
assert(#assert(O.office_input({})).samples==0)
assert(O.office_input({office,{id='bad',field_pad=0,slices={malformed}}})==nil)
print('GSA_MTA_PORT_WORKS_OFFICE_WINDOW_CAPTURE_PASS selected measured protected returns only')

local density=assert(O.office_density(reviewed.samples))
assert(density.scientific_count>0 and density.scientific_count<=#reviewed.samples)
assert(density.total_cells==400 and density.summed_cell_points==density.scientific_count)
for cell in pairs(density.cells) do assert(cell:sub(1,6)=='south:') end
assert(density.covered_by_side[2]==0 and density.covered_by_side[3]==0 and density.covered_by_side[4]==0)
assert(O.office_density(assert(O.office_input({office})).samples).scientific_count==0)
print('GSA_MTA_PORT_WORKS_OFFICE_DENSITY_CAPTURE_PASS measured southern worksite strip only')

local panels=assert(O.office_panels(reviewed.samples))
assert(panels.plane_counts[2]==0 and panels.plane_counts[3]==0 and panels.plane_counts[4]==0)
assert(panels.absolute=='failed' and panels.relative=='insufficient_data' and panels.relative_rmse_m==nil)
print('GSA_MTA_PORT_WORKS_OFFICE_PANELS_CAPTURE_PASS a measured single strip cannot certify all panels')
