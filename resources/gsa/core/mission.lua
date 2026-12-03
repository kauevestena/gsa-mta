-- Server-authoritative domain session; caller supplies observations and semantic eligibility.
local S,C=GSA.science,GSA.codec
local M={}
GSA.mission=M
function M.new(m,p,variant)
    assert(m.datum_id==S.datum_id and m.profile_id==p.id,'profile/datum mismatch')
    assert(variant=='hazardous' or variant=='calm')
    return {mission_id=m.id,profile_id=p.id,datum_id=m.datum_id,variant=variant,setup={},rtk={},base_log={},shots={},unlock_count=0}
end
function M.base(s,m,event,height,observed)
    local q=S.setup(s.setup,m,event)
    if q.state=='active' and observed and height then
        local entry={tick=event.tick,base_id=m.base_mark_id,datum_id=m.datum_id,profile_id=s.profile_id,antenna_height_m=height,antenna_observed_enu_m=observed}
        local previous=s.base_log[#s.base_log]
        assert(not previous or event.tick>previous.tick,'nonmonotone base observation')
        s.base_log[#s.base_log+1]=entry
        s.correction=S.correction(m.base_mark_enu_m,height,observed); s.base_active=true
    end
    return q
end
function M.fix(s,p,e)
    assert(e.base_active==s.base_active or (not e.base_active and not s.base_active),'base state mismatch')
    s.solution=S.rtk(s.rtk,p,e).solution
    if s.solution~='rtk_fix' then s.pending=nil end
    return s.solution
end
function M.begin_shot(s,m,tick,id)
    assert(s.solution=='rtk_fix' and s.base_active,'fixed solution required')
    local valid=false;for _,mark in ipairs(m.checkpoint_ids) do if id==mark then valid=true end end
    assert(valid,'unknown mark'); s.interrupted=nil
    s.pending={tick=tick,mark_id=id}
end
function M.hazard(s)
    if s.variant=='calm' then return false end
    local interrupted=s.pending~=nil
    s.pending=nil;s.interrupted=interrupted;s.rtk={};s.solution=nil
    return interrupted
end
function M.finish_shot(s,m,tick,id,height,observed)
    if s.interrupted then return 'occupation_interrupted' end
    if not s.pending or s.solution~='rtk_fix' or not s.base_active or not s.correction then return 'fix_required' end
    if tick-s.pending.tick<m.occupation_ticks then return 'occupation_incomplete' end
    local shot={shot_id=id,mark_id=s.pending.mark_id,mark_enu_m=S.reduce(observed,height,s.correction),solution=s.solution,tick=tick,datum_id=s.datum_id,profile_id=s.profile_id,base_id=m.base_mark_id,antenna_height_m=height,antenna_observed_enu_m=observed,correction_enu_m=s.correction}
    for _,old in ipairs(s.shots) do
        if old.shot_id==id then
            assert(C.encode(old)==C.encode(shot),'conflicting shot ID');s.pending=nil;return nil
        end
    end
    s.shots[#s.shots+1]=shot;s.pending=nil
end
function M.accepted(s)
    local ids,seen={},{}
    for _,shot in ipairs(s.shots) do if not seen[shot.mark_id] then seen[shot.mark_id]=true;ids[#ids+1]=shot.mark_id end end
    table.sort(ids); return ids
end
function M.submit(s,m,refs)
    if s.unlock_count==1 then return {status='already_settled',unlock_id=s.unlock_id,unlock_count=1} end
    local q=S.qc(m,refs,s.shots,{m.base_mark_id})
    if q.status=='approved' then
        s.unlock_id=m.unlock_id;s.unlock_count=1
        return {status=q.status,unlock_id=s.unlock_id,unlock_count=1,rmse_3d_m=q.rmse_3d_m}
    end
    return {status=q.status,unlock_count=0}
end
-- Storage callbacks are engine-owned. Restore committed data, not incomplete dwell.
function M.save(s,write)
    local copy=C.decode(C.encode(s))
    copy.schema_version=1
    copy.pending=nil;copy.rtk={};copy.solution=nil;copy.interrupted=nil
    if not copy.base_active then copy.setup={} end
    write(C.encode(copy))
end
function M.load(read,m,p)
    local s=C.decode(read())
    assert(s.schema_version==1 and s.mission_id==m.id and s.datum_id==m.datum_id and s.profile_id==p.id,'invalid save identity')
    assert(s.unlock_count==0 or (s.unlock_count==1 and s.unlock_id==m.unlock_id),'invalid settlement')
    return s
end
