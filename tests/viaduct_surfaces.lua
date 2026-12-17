local root, inputs_path, expected_path=assert(arg[1]),assert(arg[2]),assert(arg[3])
for _,module in ipairs({'codec','science','calibration','lidar','tunnel_pose','tunnel_slice',
    'viaduct_field_range','viaduct_lidar_slice','tunnel_capture','viaduct_capture','viaduct_surfaces'}) do
    dofile(root..'/core/'..module..'.lua')
end
local Geometry, Capture, Replay, J=GSA.viaduct_surfaces,GSA.viaduct_capture,GSA.viaduct_lidar_slice,GSA.codec
local function read(path)
    local file=assert(io.open(path,'rb'))
    local body=J.decode(file:read('*a'))
    assert(file:close())
    return body
end
local inputs, expected=read(inputs_path),read(expected_path)
assert(inputs.suite=='hist-07-viaduct-surface/0.1.0' and expected.suite==inputs.suite)
for _,ray in ipairs(inputs.rays) do
    local hit=Geometry.cast(ray.origin_enu_m,ray.direction,ray.limit_m)
    local want=expected.rays[ray.id]
    if want==J.null then
        assert(not hit,ray.id)
    else
        assert(hit and hit.surface_id==want[1] and math.abs(hit.distance_m-want[2])<1e-7,ray.id)
        assert(J.encode(hit.normal_enu)==J.encode(want[3]),ray.id)
    end
end

-- Send actual intersections through the prepared field capture, excluding
-- simulated map metadata from the saved return. No detector/noise claim.
local panel_hits=0
local slice=assert(Capture.record(116,'kombi',{500680,7401200,100},0,0,true,false,
    function(source,direction,limit)
        local hit=Geometry.cast(source,direction,limit)
        if not hit then return {} end
        if hit.surface_id=='ViaductCheckPanel1' then panel_hits=panel_hits+1 end
        return {{range_m=hit.distance_m,total=1,number=1,intensity=.7,rain=false,surface_id=hit.surface_id}}
    end))
assert(panel_hits>0)
assert(slice.returns[1].surface_id==nil)
local replay=Replay.reconstruct(slice)
local hits=0
for _,point in ipairs(replay.samples) do
    if math.abs(point.up-105.48)<.015 then hits=hits+1 end
end
assert(hits==panel_hits)
print('GSA_MTA_VIADUCT_SURFACES_PASS eight shared rays and measured underside replay')
