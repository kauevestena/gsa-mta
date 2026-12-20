local asset=assert(io.open('resources/gsa_park_course/assets/gsa_park_markings.dff','rb'))
assert(asset:seek('end')>60000)
asset:close()
dofile('resources/gsa/core/park_sprint.lua')
dofile('resources/gsa/client/park_visual_frame.lua')
exports={gsa={parkArtControl=function(_,...) return parkArtControl(...) end}}
local events, objects, models, dffs = {}, {}, {}, {}
local dimension, interior=0,0
local calls, high, missing, fail=0,false,false,nil
local pose={}
localPlayer={}
resourceRoot={}
function addEventHandler(name,where,cb) events[name]={where,cb} end
function getElementDimension() return dimension end
function getElementInterior() return interior end
function isElement(e) return objects[e] or dffs[e] end
function processLineOfSight(x,y,z,xx,yy,zz,buildings,vehicles,peds,props)
    assert(x==xx and y==yy and zz<z and buildings and not vehicles and not peds and props)
    calls=calls+1
    if missing and calls%24==2 then return false end
    return true,x,y,z-(high and 0.40 or 0.59)
end
function engineRequestModel(kind)
    assert(kind=='object' and next(models)==nil)
    if fail=='request' then return false end
    models[42]=true; return 42
end
function engineLoadDFF(path)
    assert(path=='assets/gsa_park_markings.dff')
    if fail=='load' then return false end
    local o={}; dffs[o]=true; return o
end
function engineReplaceModel(dff,model) return dffs[dff] and models[model] and fail~='replace' end
function engineSetModelLODDistance(model,dist) return models[model] and dist==180 and fail~='lod' end
function createObject(model,x,y,z,rx,ry,rz)
    assert(models[model] and rx==0 and ry==0)
    if fail=='object' then return false end
    pose={x,y,z,rz}; local o={}; objects[o]=true; return o
end
function setElementCollisionsEnabled(o,enable) assert(objects[o] and not enable); o.noncolliding=true; return fail~='collision' end
function setElementDimension(o,wanted) assert(objects[o] and wanted==7); o.dimension=wanted; return fail~='dimension' end
function setElementFrozen(o,enable) assert(objects[o] and enable); o.fixed=true; return fail~='freeze' end
function destroyElement(o) objects[o]=nil; dffs[o]=nil end
function engineFreeModel(model) assert(next(objects)==nil and models[model]); models[model]=nil end
local function clean() assert(not next(objects) and not next(dffs) and not next(models)) end
dofile('resources/gsa_park_course/client.lua')
clean()
local a,b,c={120,300,18},{121.4,500,18},{116,300,18}
assert(not mountParkArt(a,b,c,0) and calls==0)
assert(not mountParkArt(a,b,c,7) and calls==0)
dimension=7; interior=1
assert(not mountParkArt(a,b,c,7) and calls==0)
interior=0
assert(not mountParkArt(a,b,{124,300,18},7) and calls==0)
high=true
local bad,why,detail=mountParkArt(a,b,c,7)
assert(not bad and why=='unverified_course_ground' and detail.checked==24 and detail.scope=='sampled_only')
assert(#detail.issues==24 and detail.issues[1].reason=='insufficient_paint_clearance')
high=false; clean()
missing=true
bad,why,detail=mountParkArt(a,b,c,7)
assert(not bad and why=='unverified_course_ground' and detail.checked==23 and #detail.issues==1)
local issue=detail.issues[1]
assert(issue.sample==2 and issue.reason=='missing')
assert(math.abs(issue.target[1]-121.32)<1e-8 and math.abs(issue.target[2]-308.8)<1e-8 and issue.target[3]==18)
missing=false; clean()
for _,step in ipairs({'request','load','replace','lod','object','collision','dimension','freeze'}) do
    fail=step; assert(not mountParkArt(a,b,c,7)); clean()
end
fail=nil
local object=assert(mountParkArt(a,b,c,7))
assert(object.noncolliding and object.dimension==7 and object.fixed)
assert(math.abs(pose[1]-120)<1e-8 and math.abs(pose[2]-400)<1e-8 and pose[3]==18 and math.abs(pose[4]-90)<1e-8)
assert(not mountParkArt(a,b,c,7))
local e=events.onClientElementDimensionChange
assert(e[1]==localPlayer and e[2]()); clean()
assert(mountParkArt(a,b,c,7)); e=events.onClientResourceStop
assert(e[1]==resourceRoot and e[2]()); clean()
assert(not unmountParkArt())
print('GSA_MTA_PARK_PRIVATE_ART_MOCK_PASS')
