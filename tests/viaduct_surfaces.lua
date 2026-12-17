local root, inputs_path, expected_path=assert(arg[1]),assert(arg[2]),assert(arg[3])
for _,module in ipairs({'codec','science','calibration','lidar','tunnel_pose','tunnel_slice',
    'viaduct_field_range','viaduct_lidar_slice','tunnel_capture','viaduct_capture','viaduct_surfaces','tunnel_returns','viaduct_returns'}) do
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

-- Test the detector separately from truth intersections and then advance
-- one continuous stream across two genuine capture slices.
local Detector=GSA.viaduct_returns
local function near(a,b) assert(math.abs(a-b)<1e-8,string.format('%.12f != %.12f',a,b)) end
local function fixed(values,normal)
    local i=0
    return {
        uniform=function() i=i+1; return assert(values[i],'unexpected random draw') end,
        normal=function() return assert(normal,'unexpected normal draw') end,
    }
end
local origin,up={500680,7401200,102},{0,0,1}
local hit=Detector.sampler(fixed({.9},1))(origin,up,50,.02,false)[1]
near(hit.range_m,3.5)
assert(hit.intensity==.90 and not hit.rain and not hit.surface_id)
assert(#Detector.sampler(fixed({.91}))(origin,up,50,.02,false)==0)
-- No short cap: a clear dry ray can hit the underside past six metres.
near(Detector.sampler(fixed({.1},0))({500674,7401200,100.98},{.8,0,.6},50,.02,false)[1].range_m,7.5)
local forced_rain={uniform=function(self)
    self.count=(self.count or 0)+1
    return self.count%2==1 and .019 or .5
end}
local wet=assert(Capture.record(116,'kombi',{500680,7401200,100},0,0,true,true,Detector.sampler(forced_rain)))
assert(#wet.returns>0 and forced_rain.count==2*#wet.returns)
for _,r in ipairs(wet.returns) do
    near(r.range_m,19)
    assert(r.rain and r.intensity==.15 and r.surface_id==nil)
end

local function acquisition()
    local pulse=Detector.sampler()
    local records={}
    for _,tick in ipairs({116,117}) do
        local record=assert(Capture.record(tick,'kombi',{500680,7401200,100},0,0,true,false,pulse))
        assert(#Replay.reconstruct(record).samples==#record.returns)
        records[#records+1]=record
    end
    return J.encode(records)
end
assert(acquisition()==acquisition())
print('GSA_MTA_VIADUCT_DETECTOR_PASS concrete probability, noise, wet returns and deterministic measured replay')
