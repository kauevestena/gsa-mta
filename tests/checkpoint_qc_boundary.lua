local root=assert(arg[1])
dofile(root..'/core/codec.lua')
dofile(root..'/core/science.lua')
dofile(root..'/core/mission.lua')
local S,N=GSA.science,GSA.codec.null
local mission={checkpoint_ids={'a','b','c'},max_rmse_3d_m=.1}
local a={mark_id='a',enu_m={0,0,0}}
local b={mark_id='b',enu_m={10,0,0}}
local c={mark_id='c',enu_m={20,0,0}}
local sa={shot_id='1',mark_id='a',mark_enu_m={0.05,0,0}}
local sb={shot_id='2',mark_id='b',mark_enu_m={10,0,0}}
local sc={shot_id='3',mark_id='c',mark_enu_m={20,0,0}}
local function invalid(r,reason)
    assert(r.status=='invalid' and r.reason==reason and r.rmse_3d_m==N and r.completeness<=1)
end
-- Three rows do not substitute for three independent checkpoints.
invalid(S.qc(mission,{a,a,a},{sa},{}),'duplicate_checkpoint_reference')
invalid(S.qc(mission,{a,b,c,a},{sa,sb,sc},{}),'duplicate_checkpoint_reference')
invalid(S.qc(mission,{a,b,{mark_id='c',enu_m={0/0,0,0}}},{sa,sb,sc},{}),'invalid_checkpoint_reference')
invalid(S.qc(mission,{a,b,c},{sa,sb,{shot_id='3',mark_id='c',mark_enu_m={0/0,0,0}}},{}),'invalid_checkpoint_measurement')
local missing=S.qc(mission,{a,b},{sa,sb},{})
assert(missing.status=='insufficient' and missing.completeness==2/3 and missing.rmse_3d_m==N)
local good=S.qc(mission,{a,b,c},{sa,sb,sc},{})
assert(good.status=='approved' and good.completeness==1 and math.abs(good.rmse_3d_m-.05/math.sqrt(3))<1e-12)
local control=S.qc(mission,{a,b,c},{sa,sb,sc},{'a'})
assert(control.status=='invalid' and control.reason=='checkpoint_used_as_control')
local retake=S.qc(mission,{a,b,c},{sa,sa,{shot_id='4',mark_id='a',mark_enu_m={.06,0,0}},sb,sc},{})
assert(retake.status=='approved' and math.abs(retake.rmse_3d_m-.06/math.sqrt(3))<1e-12)
local session={shots={sa},unlock_count=0}
mission.base_mark_id='base'; mission.unlock_id='next'
local refused=GSA.mission.submit(session,mission,{a,a,a})
assert(refused.status=='invalid' and refused.unlock_count==0 and session.unlock_count==0)
session.shots={sa,sb,sc}
local accepted=GSA.mission.submit(session,mission,{a,b,c})
assert(accepted.status=='approved' and accepted.unlock_count==1 and accepted.unlock_id=='next')
print('GSA_MTA_CHECKPOINT_QC_BOUNDARY_PASS 10')
