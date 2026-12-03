-- Read only inputs, never expected results. All calculations use resource core.
local folder,spec,out,rev,digest=arg[1],arg[2],arg[3],arg[4],arg[5]
dofile(folder.."/core/codec.lua")
dofile(folder.."/core/science.lua")
dofile(folder.."/core/mission.lua")
local C,S,M=GSA.codec,GSA.science,GSA.mission
local N=C.null
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local function write(path,s) local f=assert(io.open(path,'wb'));assert(f:write(s));assert(f:close()) end
local function json(path) return C.decode(read(spec.."/"..path)) end
local inputs,p,m,e=json("fixtures/inputs.json"),json("content/profile.json"),json("content/mission.json"),json("content/evaluation.json")
local ref={};for _,r in ipairs(e.references) do ref[r.mark_id]=r.enu_m end
local zero={0,0,0}
local function trace(x)
    local s=M.new(m,p,x.variant)
    local result={}
    local shared={2,-1,0.5}
    local function eligible(t,cmd) return {tick=t,command=cmd,safe_zone=true,sunlit=true,on_foot=true,have_kit=true,distance_m=0} end
    local function fix(t)
        local mark=s.pending and ref[s.pending.mark_id] or m.base_mark_enu_m
        local d=S.sub(mark,m.base_mark_enu_m)
        return M.fix(s,p,{tick=t,openness=0.8,base_active=s.base_active,correction_valid=s.correction~=nil,rover_compatible=true,signal_available=true,horizontal_baseline_m=math.sqrt(d[1]^2+d[2]^2)})
    end
    for _,ev in ipairs(x.events) do
        local t,op,d,probe=ev.tick,ev.op,ev.data,ev.probe
        local v
        if op=='start_base' then M.base(s,m,eligible(t,'start'))
        elseif op=='finish_base' then M.base(s,m,eligible(t,'advance'),2,S.observe(m.base_mark_enu_m,2,shared,zero,zero,0))
        elseif op=='begin_fix' then s.interrupted=nil;fix(t)
        elseif op=='begin_shot' then fix(t);M.begin_shot(s,m,t,d.mark_id)
        elseif op=='finish_shot' then
            local reason
            if s.interrupted then reason=M.finish_shot(s,m,t,d.shot_id,1.5,nil)
            else
                fix(t)
                local obs=S.observe(ref[s.pending.mark_id],1.5,shared,{d.east_observation_error_m,0,0},zero,0)
                reason=M.finish_shot(s,m,t,d.shot_id,1.5,obs)
            end
            v={accepted_mark_ids=M.accepted(s)}
            if probe=='exposed_attempt' then v.reason=reason or N end
        elseif op=='hazard' then v={interrupted=M.hazard(s),base_active=s.base_active==true}
        elseif op=='submit' then v=M.submit(s,m,e.references)
        elseif op=='save_reload' then
            local before=C.encode(s.base_log)
            local path=os.tmpname()
            M.save(s,function(data) write(path,data) end)
            s=M.load(function() return read(path) end,m,p)
            os.remove(path)
            v={accepted_mark_ids=M.accepted(s),base_log_preserved=before==C.encode(s.base_log),unlock_count=s.unlock_count}
        else error('unknown trace op '..op) end
        if probe~=N then assert(v,'missing probe');result[probe]=v end
    end
    return result
end
local cases={}
for _,case in ipairs(inputs.cases) do
    local x=case.input;local result={}
    if case.kind=='frame' then
        local localp=S.to_engine(x.enu_m); local enu=S.from_engine(localp)
        local g,h=S.heights(enu)
        result.round_trip={enu_m=enu,local_enu_offset_m=localp,geoid_m=g,orthometric_height_m=h}
    elseif case.kind=='transform' then
        for i,t in ipairs(x.sensor_times_s) do local v=S.transform(x,t);result['sample-'..(i-1)]={enu_m=v or N,valid=v~=nil} end
    elseif case.kind=='rtk_epochs' then
        local state={}
        for _,ev in ipairs(x.epochs) do result['tick-'..ev.tick]=S.rtk(state,p,ev) end
    elseif case.kind=='correction' then
        local c=S.correction(x.base_mark_enu_m,x.base_antenna_height_m,x.base_antenna_observed_enu_m)
        result.corrected={correction_enu_m=c,mark_enu_m=S.reduce(x.rover_antenna_observed_enu_m,x.rover_antenna_height_m,c)}
        result.correction_missing={correction_enu_m=N,mark_enu_m=S.reduce(x.rover_antenna_observed_enu_m,x.rover_antenna_height_m)}
    elseif case.kind=='applied_precision' then
        local c=S.correction(m.base_mark_enu_m,2,S.observe(m.base_mark_enu_m,2,x.shared_error_enu_m,zero,zero,0))
        local regimes={{'autonomous',p.autonomous_sigma_m},{'rtk-float',p.float_sigma_m,c},{'rtk-fix',p.fix_sigma_m,c}}
        for _,r in ipairs(regimes) do
            local obs=S.observe(x.rover_true_mark_enu_m,x.rover_antenna_height_m,x.shared_error_enu_m,x.local_multipath_enu_m,x.standard_normal_enu,r[2])
            result[r[1]]={mark_enu_m=S.reduce(obs,x.rover_antenna_height_m,r[3])}
        end
    elseif case.kind=='setup' then
        local state={};for _,ev in ipairs(x.events) do result[ev.label]=S.setup(state,m,ev) end
    elseif case.kind=='qc' then
        for _,sub in ipairs(x.submissions) do result[sub.label]=S.qc(m,e.references,sub.shots,sub.controls_used) end
    elseif case.kind=='mission_trace' then result=trace(x)
    elseif case.kind=='legacy_facades' then result.quote=S.facades(x)
    else error('unknown case '..case.kind) end
    cases[case.id]=result
end
write(out,C.encode({schema_version=1,spec_version=inputs.spec_version,input_sha256=digest,implementation='gsa-mta',revision=rev,runtime='headless '.._VERSION,cases=cases})..'\n')
