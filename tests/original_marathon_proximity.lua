local root_path,fixture=arg[1],arg[2]
for _,m in ipairs({'codec','original_marathon_proximity'}) do dofile(root_path..'/core/'..m..'.lua') end
local M,J=GSA.originalMarathonProximity,GSA.codec
local f=assert(io.open(fixture,'rb'));local trace=J.decode(f:read('*a'));f:close()
local function vec(v)return type(v)=='table' and #v==3 and v or nil end
assert(trace.scope=='original_marathon_placement_and_next_tick_input_not_event_scheduler')
assert(trace.source.original_revision=='1db0140b0797818020cda4c97115e67db3e03b2e')
assert(trace.source.handler_blob=='6ef3d9ba2f79de51e7251a9f55fafad3563c73f2' and trace.source.order_blob=='4e20cc8c844a562e5b65f4d03652fa98b81a066e')
assert(#trace.placement==9 and #trace.controls==12)
for _,c in ipairs(trace.placement) do
    local result,ok=M.center(c.tick,c.position,type(c.event)=='string' and c.event or nil,c.visible,c.calm,vec(c.prior_center),c.skip_handler)
    assert(ok,c.id)
    local expected=vec(c.after_center)
    if expected then assert(result,c.id);for i=1,3 do assert(math.abs(result[i]-expected[i])<1e-8,c.id) end
    else assert(result==nil,c.id) end
end
for _,c in ipairs(trace.controls) do
    local result=M.control(c.mode,c.position,vec(c.prior_center),c.dog_stumble_s,c.input)
    assert(result,c.id)
    for i=1,4 do assert(result[i]==c.output[i],c.id..' '..i) end
end
assert(M.control('Unknown',{0,0,0},nil,0,{1,0,0,false})==nil)
local v,ok=M.center(-1,{0,0,0},'marathon',true,false,nil,false);assert(v==nil and not ok)
print('GSA_MTA_ORIGINAL_MARATHON_PROXIMITY_PASS 9 12')
