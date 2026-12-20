dofile(assert(arg[1])..'/core/park_sprint.lua')
local park=GSA.park_sprint
local control=assert(park.course_visual_control({120,300,18},{121.4,500,18},{116,300,18}))
local targets=assert(park.course_visual_ground_targets(control))
assert(#targets==24 and not park.course_visual_ground_targets(nil))
local function near(a,b) return math.abs(a-b)<1e-9 end
-- First expected centre: original 20% of the first 44m leg, north
-- -1.32m; rotate a quarter turn and preserve the reference height.
local t=targets[2]
assert(near(t[1],121.32) and near(t[2],308.8) and near(t[3],18))
local function floor(up)
    local p={}
    for i,q in ipairs(targets) do p[i]={q[1],q[2],q[3]+up} end
    return p
end
local function report(p) return assert(park.course_visual_ground_report(control,p)) end
for _,u in ipairs({-0.200,-0.205,-0.175}) do
    local ok=report(floor(u))
    assert(ok.ok and ok.checked==24 and ok.scope=='sampled_only' and #ok.issues==0)
end
local flat=report(floor(0))
assert(not flat.ok and flat.checked==24 and #flat.issues==24)
assert(flat.issues[1].reason=='insufficient_paint_clearance')
local r=floor(-0.190)
r[1][3]=r[1][3]-0.03
r[2][1]=r[2][1]+0.025
r[3]=nil
r[5][3]=math.huge
local bad=report(r)
assert(not bad.ok and bad.checked==21 and #bad.issues==4)
local desired={'strip_above_surface','wrong_position','missing','invalid'}
for j,item in ipairs(bad.issues) do
    assert(item.reason==desired[j] and item.sample==({1,2,3,5})[j])
end
print('GSA_MTA_PARK_VISUAL_GROUND_PASS 24')
