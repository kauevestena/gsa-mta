local root_path,fixture=arg[1],arg[2]
for _,m in ipairs({'codec','original_trio_proximity'}) do dofile(root_path..'/core/'..m..'.lua') end
local M,J=GSA.originalTrioProximity,GSA.codec
local f=assert(io.open(fixture,'rb'));local trace=J.decode(f:read('*a'));f:close()
assert(trace.scope=='original_trio_placement_horn_and_cooldown_not_scheduler')
assert(trace.source.original_revision=='1db0140b0797818020cda4c97115e67db3e03b2e')
assert(trace.source.handler_blob=='6ef3d9ba2f79de51e7251a9f55fafad3563c73f2' and trace.source.order_blob=='4e20cc8c844a562e5b65f4d03652fa98b81a066e')
assert(trace.source.stabilizer_blob=='c7ec1d2385c978cda1b7415872e097fbc0af41c0')
assert(#trace.cases==16)
for _,c in ipairs(trace.cases) do
    local x=assert(M.advance(c.tick,c.position,c.event,c.visible,c.calm,c.skip_handlers,c.dt_s,c.before_cooldown_s,c.before_stress,c.fled),c.id)
    if type(c.center)=='table' and #c.center==3 then
        assert(x.center,c.id);for i=1,3 do assert(math.abs(x.center[i]-c.center[i])<1e-8,c.id) end
        assert(x.yaw==c.yaw_quarter_turn,c.id)
    else assert(x.center==nil and x.yaw==nil,c.id) end
    assert(x.horn==c.horn and math.abs(x.cooldown-c.after_cooldown_s)<1e-9 and x.stress==c.after_stress,c.id)
end
assert(M.advance(-1,{0,0,0},'trio',true,false,false,1,0,0,false)==nil)
print('GSA_MTA_ORIGINAL_TRIO_PROXIMITY_PASS 16')
