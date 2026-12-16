local root=assert(arg[1])
for _,m in ipairs({'codec','science','calibration','lidar','navigation','tunnel_pose',
    'tunnel_slice','tunnel_capture','tunnel_surfaces'}) do dofile(root..'/core/'..m..'.lua') end
local G, C, Slice = GSA.tunnel_surfaces, GSA.tunnel_capture, GSA.tunnel_slice
local n,floor=7401820,99.575
local function near(a,b,eps)
    assert(math.abs(a-b)<eps,string.format('%.9f != %.9f',a,b))
end
local function witness(src,dir,range,id,dist,axis,sgn)
    local hit=assert(G.cast(src,dir,range))
    assert(hit.surface_id==id,hit.surface_id)
    near(hit.distance_m,dist,1e-8)
    if axis then
        for i=1,3 do assert(hit.normal_enu[i]==(i==axis and sgn or 0)) end
    end
end
witness({500700,n,102},{0,0,-2},10,'PortLidarDeck',102-floor,3,1)
witness({500656,n,102},{0,0,-1},10,'PortLidarDeck',102-floor,3,1) -- portal pad is paint only
witness({500780,n+2,102},{0,0,-1},10,'PortLidarDeck',102-floor,3,1) -- lane edge is paint only
witness({500688,n,102},{0,0,1},10,'TunnelRoof',3.1,3,-1) -- not the ceiling lamp
witness({500780,n,102},{0,-1,0},10,'TunnelWall0',4.7,2,1)
witness({500780,n,102},{0,1,0},10,'TunnelWall2',4.7,2,-1)
for i,e in ipairs({500710,500780,500850}) do
    witness({e,n,102},{0,0,-1},10,'TunnelCheck'..(i-1),102-floor-.04*i,3,1)
    witness({e,n+1.01,102},{0,0,-1},10,'PortLidarDeck',102-floor,3,1)
end
assert(G.cast({500679.99,n,102},{0,0,1},10)==nil)
assert(G.cast({500880.01,n,102},{0,0,1},10)==nil)
assert(G.cast({500780,n,102},{0,1,0},4.69)==nil)
assert(G.cast({501000.1,n,102},{0,0,-1},10)==nil)
assert(not pcall(G.cast,{500780,n,102},{0,0,0},10))

-- Passive, noiseless hit witness through the actual recorded scan path.
-- It isn't the original detector/noise model nor player clearance geometry.
local q=math.sqrt(.5)
local mount={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,q,0,q},time_offset_s=0}
local rack={calibrated=true,physical=mount,estimate=mount}
local plate_hits=0
local slice=assert(C.record(123,'lidar-bench',{500780,n,100},math.pi/2,rack,nil,false,
    function(src,dir,range)
        local hit=G.cast(src,dir,range)
        if not hit then return {} end
        if hit.surface_id=='TunnelCheck1' then plate_hits=plate_hits+1 end
        return {{range_m=hit.distance_m,intensity=.8,number=1,total=1,rain=false,surface_id=hit.surface_id}}
    end))
assert(plate_hits>0)
local measured=Slice.reconstruct(slice)
assert(#measured.samples==#slice.returns and slice.returns[1].surface_id==nil)
local at_plate=0
for _,point in ipairs(measured.samples) do
    if math.abs(point.up-floor-.08)<.015 then at_plate=at_plate+1 end
end
assert(at_plate==plate_hits,'reprojected actual plate hits must retain their expected height')
print('PASS HIST-06 authored surfaces: deck, walls, roof, withheld plates and measured capture')
