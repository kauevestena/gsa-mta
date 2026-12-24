-- Prepared original PPK control/CQ gate, source-pinned by gsa-spec #253 (f378116bfc2993eccc931ca0223a465cde60b884).
-- This is not a Kalman update or trajectory estimator.
GSA = GSA or {}
local C = {}
GSA.originalPpkControlGate = C

local function finite(n)
    return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge
end
local function vec(v)
    return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3])
end
local function outcome(applied,checkpoint,outlier,distance,reason)
    return {applied=applied,rejected_as_cq_checkpoint=checkpoint,flagged_as_outlier=outlier,
        mahalanobis_distance=distance,reason_key=reason}
end

function C.reference(input)
    if type(input)~='table' or type(input.point_id)~='string' or input.point_id=='' or
        type(input.is_checkpoint)~='boolean' or type(input.reserved_ids)~='table' then return nil end
    local reserved=input.is_checkpoint
    for _,id in ipairs(input.reserved_ids) do
        if type(id)~='string' then return nil end
        if id==input.point_id then reserved=true end
    end
    if reserved then return outcome(false,true,false,0,'CQ_CHECKPOINT_FORBIDDEN_IN_ESTIMATION') end
    local sigma=input.declared_sigma_m
    if not finite(sigma) or sigma<=0 then return nil,'invalid_declared_sigma' end
    local p,r=input.prior_position_covariance_m2,input.residual_enu_m
    if not vec(r) or type(p)~='table' or #p~=3 then return nil end
    for i=1,3 do if not vec(p[i]) then return nil end end
    local s={{},{},{}}
    for i=1,3 do
        for j=1,3 do
            if p[i][j]~=p[j][i] then return nil end
            s[i][j]=p[i][j]+(i==j and sigma*sigma or 0)
            if not finite(s[i][j]) then return nil end
        end
    end
    local l={{0,0,0},{0,0,0},{0,0,0}}
    -- Prepared SPD innovation covariance; Cholesky solve without inverse.
    for i=1,3 do
        for j=1,i do
            local v=s[i][j]
            for k=1,j-1 do v=v-l[i][k]*l[j][k] end
            if not finite(v) or (i==j and v<=0) then return nil end
            l[i][j]=i==j and math.sqrt(v) or v/l[j][j]
            if not finite(l[i][j]) then return nil end
        end
    end
    local y={}
    local d2=0
    local axis=false
    for i=1,3 do
        local v=r[i]
        for j=1,i-1 do v=v-l[i][j]*y[j] end
        y[i]=v/l[i][i]
        d2=d2+y[i]*y[i]
        if math.abs(r[i])/math.sqrt(s[i][i])>3 then axis=true end
    end
    if not finite(d2) then return nil end
    local distance=math.sqrt(math.max(0,d2))
    local outlier=axis or distance>3.76
    return outcome(not outlier,false,outlier,distance,outlier and 'CONTROL_OUTLIER_3SIGMA' or 'CONTROL_APPLIED')
end
