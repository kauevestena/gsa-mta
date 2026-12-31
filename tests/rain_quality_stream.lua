local resource,density_dir,panel_dir=assert(arg[1]),assert(arg[2]),assert(arg[3])
for _,n in ipairs({'codec','rain_reference_layout','rain_office_density','rain_office_panels','rain_quality_stream'}) do
 dofile(resource..'/core/'..n..'.lua')
end
local J,L,D,P,Q=GSA.codec,GSA.rain_reference_layout,GSA.rain_office_density,GSA.rain_office_panels,GSA.rain_quality_stream
local function read(path)
 local f=assert(io.open(path,'rb'));local x=J.decode(f:read('*a'));f:close();return x
end
local function run(rows,revoked)
 local queue,answer={},{}
 local ticks=0
 Q.start(rows,function(fn)queue[#queue+1]=fn;assert(#queue==1)end,
 function()return not revoked or ticks<2 end,
 function(ok,value)assert(#answer==0);answer={ok,value}end)
 while #queue>0 do
  local f=table.remove(queue,1);ticks=ticks+1;f()
  assert(ticks<=200 and #answer<=2)
 end
 assert(#answer==2)
 return answer[1],answer[2],ticks
end
local cases=0
local function compare(samples)
 local before=J.encode(samples)
 local ok,r=run(samples);assert(ok,tostring(r))
 local d,p=D.review(samples),P.review_prepared(samples)
 assert(J.encode(r.density)==J.encode(d))
 assert(J.encode(r.panels)==J.encode(p))
 assert(r.cloud_pass==(d.coverage_pass and d.mean_density_pass and p.absolute_status=='passed' and p.relative_status=='passed'))
 assert(J.encode(samples)==before)
 cases=cases+1
end
for _,case in ipairs(read(density_dir..'/inputs.json').cases) do
 local rows=D.prepared_example(case.fill_first_cells,case.points_per_cell)
 for _,p in ipairs(case.explicit_enu_m or {}) do
  local id=#rows+1;rows[id]={id=id,time_s=1+id/60,number=1,position_enu_m=p}
 end
 if case.omit_last_sample then rows[#rows]=nil end
 if case.append_last_identity_and_spatial_duplicates then
  local a=rows[#rows];rows[#rows+1]=a
  rows[#rows+1]={id=10001,time_s=a.time_s,number=a.number,position_enu_m=a.position_enu_m}
 end
 compare(rows)
end
for _,case in ipairs(read(panel_dir..'/inputs.json').cases) do
 compare(P.prepared_example(case.residuals_by_panel_m,case.additional_enu_m))
end
compare({})
local site=L.read()
local q=site.panels[1].point
local r=site.panels[2].point
local rows={{id=1,time_s=2,number=1,position_enu_m=q},
 {id=2,time_s=2,number=1,position_enu_m=q}, -- new ID but global scientific duplicate
 {id=2,time_s=3,number=1,position_enu_m=r}, -- same ID now inside another panel
 {id=3,time_s=2,number=2,position_enu_m=q},
 {id=4,time_s=2.000000002,number=1,position_enu_m=q}}
compare(rows)
local edge={501650,7400838,99.65}
compare({{id=1,time_s=2,number=1,position_enu_m=edge}})
assert(not run({invalid=true}))
assert(not run({{id=1,time_s=math.huge,number=1,position_enu_m=edge}}))
local full={}
for i=1,160000 do
 local group=math.floor((i-1)/40000)+1
 local p=group<=3 and site.panels[group].point or {501350.25,7400834.25,99.65}
 full[i]={id=i,time_s=1+i/60,number=1,position_enu_m=p}
end
local ok,v,ticks=run(full);assert(ok and ticks>100)
assert(J.encode(v.density)==J.encode(D.review(full)))
assert(v.density.in_support==160000 and v.density.unique==160000 and v.density.covered==4)
assert(v.panels.in_office==160000 and J.encode(v.panels.plane_counts)=='[40000,40000,40000]')
assert(v.panels.absolute_status=='passed' and v.panels.worst_plane_rmse_m==0)
assert(v.panels.relative_status=='passed' and v.panels.relative_pair_count==2 and v.panels.relative_rmse_m<1e-9)
assert(not v.cloud_pass)
local stale,reason=run(full,true);assert(not stale and reason=='quality_selection_changed')
full[#full+1]=full[1];assert(not run(full))
print('GSA_MTA_RAIN_QUALITY_STREAM_PASS',cases,160000,ticks)
