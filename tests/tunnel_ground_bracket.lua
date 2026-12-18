local root=assert(arg[1])
for _,file in ipairs({'tunnel_pose','tunnel_tick_window','tunnel_ground_bracket'}) do dofile(root..'/core/'..file..'.lua') end
local B=GSA.tunnel_ground_bracket
local function at(x,y,h,g)
    return {x=x,y=y,fx=math.cos(h),fy=math.sin(h),grounded=g}
end
local d=math.rad
local function near(x,y) assert(math.abs(x-y)<1e-8, tostring(x)..' != '..tostring(y)) end
local a=B.new(4294967276,50,0,0,1,0,at(0,1,d(179),true))
local b=B.new(4294967276,50,20,30,0,1,at(19,30,d(269),true))
assert(a and b)
local x=B.advance(a,20,at(0.12,1,d(-179),true))
local y=B.advance(b,20,at(19,30.12,d(-89),true))
assert(#x==2 and #y==2)
for i,row in ipairs(x) do
    assert(row.tick==i and row.stationary==nil and row.imu==nil and row.grounded==nil)
    assert(y[i].tick==i)
    near(row.enu_m[1],500656+i*0.05)
    near(row.enu_m[2],7401821)
    near(row.enu_m[3],100)
    for axis=1,3 do near(row.enu_m[axis],y[i].enu_m[axis]) end
    near(row.yaw_rad,y[i].yaw_rad)
    assert(math.abs(row.yaw_rad)>d(178))
end
local none,why=B.advance(a,20,at(7,7,0,true))
assert(none==nil and why=='duplicate')
local empty,status=B.advance(a,60,at(0.24,1,d(-179),false))
assert(#empty==0 and status=='unbracketed')
empty,status=B.advance(a,100,at(0.36,1,d(-179),true))
assert(#empty==0 and status=='unbracketed')
local fresh=B.advance(a,140,at(0.48,1,d(-179),true))
assert(#fresh==2 and fresh[1].tick==8 and fresh[2].tick==9)
empty,status=B.advance(a,220,at(0.72,1,d(-179),true))
assert(#empty==0 and status=='unbracketed')
fresh=B.advance(a,260,at(0.84,1,d(-179),true))
assert(#fresh==2 and fresh[1].tick==15 and fresh[2].tick==16)
local z=B.new(100,50,0,0,1,0,at(0,0,0,true))
empty,status=B.advance(z,140,at(0,0,math.pi,true))
assert(#empty==0 and status=='ambiguous_heading')
print('GSA_MTA_HARBOR_GROUNDED_BRACKET_PASS')
