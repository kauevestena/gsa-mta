local root=assert(arg[1])
for _,n in ipairs({'codec','rain_reference_layout','rain_recipe','rain_office_density','rain_recipe_stream'}) do
 dofile(root..'/core/'..n..'.lua')
end
local O,R,L,J=GSA.rain_recipe_stream,GSA.rain_recipe,GSA.rain_reference_layout,GSA.codec
local site=L.read()
local lo,hi,up=L.office_bounds(site)
local function row(i,x,y,z,intensity,id)
 return {id=id or i,time_s=i/60,number=1,position_enu_m={x,y,z},intensity=intensity}
end
local raw={}
for i=1,180 do
 local x=lo[1]+(i%19)*.23-.15
 local y=lo[2]+(i%11)*.25
 local z=up+(i%7)*.16
 raw[i]=row(i,x,y,z,(i%5)*.2,i%41)
end
-- Bright candidate, dark neighbors and crop boundary; self excluded by index.
raw[#raw+1]=row(181,hi[1],lo[2],up,.8)
raw[#raw+1]=row(182,hi[1]+.1,lo[2],up,.1,181)
raw[#raw+1]=row(183,hi[1]+.2,lo[2],up,.1,181)
local function run(rows,recipe,stop)
 local queue,results={},{}
 local calls=0
 local ok=true
 O.start(rows,recipe,function(fn)queue[#queue+1]=fn end,function()return ok end,
  function(a,b)results[#results+1]={a,b}end)
 while #queue>0 do
  local task=table.remove(queue,1);task();calls=calls+1
  assert(#results<=1 and #queue<=1 and calls<100000)
  if stop and calls==stop then ok=false end
 end
 assert(#results==1)
 return results[1],calls
end
for _,recipe in ipairs({'filtered','unfiltered'}) do
 local result=run(raw,recipe)
 assert(result[1])
 local expected,_,derived=R.review_original_office(raw,recipe,site,true)
 local x=result[2]
 assert(J.encode(x.retained_ids)==J.encode(expected.retained_ids))
 assert(J.encode(x.derived_ids)==J.encode(expected.derived_ids))
 assert(J.encode(x.derived)==J.encode(derived) and x.removed_by_recipe==expected.removed_by_recipe)
end
local invalid=run({[1]=raw[1],bad=raw[2]},'filtered')
assert(not invalid[1])
local stopped=run(raw,'filtered',1)
assert(not stopped[1] and stopped[2]=='recipe_selection_changed')
-- Full original contract capacity, deliberately across a wide region,
-- dense groups all have exactly the necessary raw support.
local full={}
for i=1,O.max_returns do
 local group=math.floor((i-1)/4)
 full[i]=row(i,lo[1]+.12+(group%250)*.42,lo[2]+.1+(math.floor(group/250)%8)*.42,up,
   (i%4==1) and .1 or .9)
end
local result,ticks=run(full,'filtered')
assert(result[1] and result[2].input_count==160000 and result[2].removed_by_recipe==40000)
assert(#result[2].retained_ids==120000 and ticks>100)
full[#full+1]=raw[1]
local too_many=run(full,'unfiltered')
assert(not too_many[1])
print('GSA_MTA_RAIN_RECIPE_STREAM_PASS',#raw,ticks)
