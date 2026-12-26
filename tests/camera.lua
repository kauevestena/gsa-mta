local root=assert(arg[1],'resource path required')
dofile(root..'/core/codec.lua')
dofile(root..'/core/science.lua')
dofile(root..'/core/camera.lua')
local C=GSA.camera
local n=0
local function near(a,b,t) assert(math.abs(a-b)<=(t or 1e-8),tostring(a)..' != '..tostring(b)) end
local function check(name,f) f();n=n+1;print('PASS '..name) end
local k={fx=100,fy=100,cx=50,cy=50,width=200,height=200,k1=0,k2=0}
check('center and off-axis',function()
    local p=assert(C.project(k,{0,0,1}));near(p[1],50);near(p[2],50)
    p=assert(C.project(k,{1,0,2}));near(p[1],100);near(p[2],50)
end)
check('radial and inverse',function()
    k.k1=0.1;local p=assert(C.project(k,{1,0,2}));near(p[1],101.25)
    local d=assert(C.ray(k,p));near(d[1]/d[3],0.5);near(d[2],0);k.k1=0
end)
check('invalid camera samples',function()
    local p,reason=C.project(k,{1,0,-1});assert(not p and reason=='behind_camera')
    p,reason=C.project(k,{100,0,1});assert(not p and reason=='outside_image')
    p,reason=C.ray(k,{200,50});assert(not p and reason=='outside_image')
end)
check('two measured rays, large ENU',function()
    local a={origin={500000,7400000,100},direction={1,0,5}}
    local b={origin={500002,7400000,100},direction={-1,0,5}}
    local p=assert(C.triangulate(a,b));near(p.enu_m[1],500001,1e-6);near(p.enu_m[2],7400000,1e-6);near(p.enu_m[3],105,1e-6);near(p.ray_separation_m,0)
end)
check('low parallax and coincident views',function()
    local a={origin={0,0,0},direction={0,0,1}}
    local b={origin={2,0,0},direction={0,0,1}}
    local p,r=C.triangulate(a,b);assert(not p and r=='insufficient_parallax')
    b.direction={-0.01,0,1};p,r=C.triangulate(a,b);assert(not p and r=='insufficient_parallax')
    b.origin={0,0,0};p,r=C.triangulate(a,b);assert(not p and r=='coincident_views')
end)
check('shared acute convergence at near-opposed camera bearings',function()
    -- Both lines intersect forward, but near-collinear directions do not
    -- satisfy the same 5-degree gate used by the shared camera contract.
    for _,case in ipairs({
        {0.1,false},{5*math.tan(math.rad(4.9)/2),false},
        {5*math.tan(math.rad(5.1)/2),true},{5,true},
    }) do
        local y,usable=case[1],case[2]
        local p,r=C.triangulate({origin={0,0,0},direction={5,y,0}},
            {origin={10,0,0},direction={-5,y,0}})
        if not usable then
            assert(not p and r=='insufficient_parallax')
        else
            assert(p,r)
            near(p.enu_m[1],5,1e-6); near(p.enu_m[2],y,1e-6); near(p.enu_m[3],0,1e-6)
            near(p.ray_separation_m,0,1e-6)
        end
    end
    print('GSA_MTA_CAMERA_ACUTE_PARALLAX_PASS 4')
end)
check('behind-ray intersection',function()
    local p,r=C.triangulate({origin={0,0,0},direction={-1,0,-5}},{origin={2,0,0},direction={1,0,-5}})
    -- Both rays point toward a valid point behind the world z-axis, so reverse only one.
    p,r=C.triangulate({origin={0,0,0},direction={-1,0,-5}},{origin={2,0,0},direction={-1,0,5}})
    assert(not p and r=='behind_ray')
end)
check('estimated pose and invalid time',function()
    local pose={trajectory={{time_s=0,position_enu_m={500000,7400000,100},body_to_map_xyzw={0,0,0,1}}},
        estimated_time_offset_s=0,lever_arm_body_m={1,0,0},sensor_to_body_xyzw={0,0,0,1}}
    local ray=assert(C.map_ray(k,{50,50},pose,0));near(ray.origin[1],500001);near(ray.direction[3],1)
    local p,r=C.map_ray(k,{50,50},pose,1);assert(not p and r=='outside_trajectory')
end)
check('malformed mount and optical transform are rejected',function()
    local function pose(lever,q)
        return {trajectory={{time_s=0,position_enu_m={500000,7400000,100},body_to_map_xyzw={0,0,0,1}}},
            estimated_time_offset_s=0,lever_arm_body_m=lever,sensor_to_body_xyzw=q}
    end
    local malformed={
        pose(nil,{0,0,0,1}),pose({1,0},{0,0,0,1}),pose({1,0/0,0},{0,0,0,1}),
        pose({1,0,0},nil),pose({1,0,0},{0,0,0,0}),pose({1,0,0},{0,0,0}),
        pose({1,0,0},{0,0,0,math.huge}),pose({1,0,0},{0,0,0,1e308})
    }
    for _,p in ipairs(malformed) do
        local ray,reason=C.map_ray(k,{50,50},p,0)
        assert(not ray and reason=='invalid_mount')
    end
    local ray,reason=C.map_ray(k,{50,50},nil,0)
    assert(not ray and reason=='invalid_mount')
    local input=pose({1,0,0},{0,0,0,1})
    for _,point in ipairs({{1,2},{1,0/0,0},{1,0,math.huge},'bad'}) do
        input.sensor_point_m=point
        local p,r=GSA.science.transform(input,0)
        assert(not p and r=='invalid_sensor_point')
    end
    input.sensor_point_m=nil
    local p,r=GSA.science.transform(input,0)
    assert(not p and r=='invalid_sensor_point')
    ray=assert(C.map_ray(k,{50,50},input,0));near(ray.origin[1],500001);near(ray.direction[3],1)
    print('GSA_MTA_CAMERA_MOUNT_BOUNDARY_PASS 14')
end)
print(n..' MMS camera kernel checks passed')
