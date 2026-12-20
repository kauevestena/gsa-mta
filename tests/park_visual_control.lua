local root=assert(arg[1])
dofile(root..'/core/park_sprint.lua')
local park=GSA.park_sprint
local function near(a,b)
    return math.abs(a-b)<1e-8
end
-- Native +north heading: +east course maps into world +y and local
-- north into world -x. The known independent controls do not use the adapter.
local start={120,300,18}
local finish={121.4,500,18}
local check={116,300,18}
local fit=assert(park.course_visual_control(start,finish,check))
local origin=fit.model_pivot
assert(near(origin[1],120) and near(origin[2],400) and near(origin[3],18))
assert(near(fit.heading_rad,math.pi/2))
local q=fit.frame.to_world(44,-6.6,4.1)
assert(near(q[1],126.6) and near(q[2],344) and near(q[3],22.1))
local recovered=fit.frame.from_world(120.2,396,18)
assert(near(recovered[1],96) and near(recovered[2],-0.2) and near(recovered[3],0))
-- Repeat at an unrelated heading/translation, including atan2 wrap.
local opposed=assert(park.course_visual_control({-71,15,7},{-271,16.4,7},{-71,11,7}))
assert(near(opposed.model_pivot[1],-171) and near(opposed.model_pivot[2],15))
-- Do not turn wrong control, a scaled baseline, reversed side, or sloping ground into a course.
for _, bad in ipairs({
    {{120,500,18},check}, {{121.4,500.002,18},check}, {{121.4,500,18.002},check},
    {finish,{124,300,18}}, {finish,{116,300,18.002}}, {finish,{116,300.002,18}},
    {finish,{116,300,math.huge}}, {{0/0,500,18},check}, {{120,300,18},check},
}) do assert(not park.course_visual_control(start,bad[1],bad[2])) end
print('GSA_MTA_PARK_VISUAL_CONTROL_PASS')
