-- Original HIST-05 ordinary photo upload guards and resource transition.
-- This is a deterministic server-only domain witness. A live caller must
-- obtain a real atomic custody receipt, never trust a client's status.
local M={}
GSA.bus_photo_offload=M
local classes={office_entry=true,unload_point=true,wifi_hotspot=true}
local ids={office_entry=true,unload_point=true,unload_point_north=true}
local eligible={Aceito=true,Coletando=true,Retrabalho=true}
local function finite(n)
    return type(n)=='number' and n==n and math.abs(n)<math.huge
end
local function point(p)
    return type(p)=='table' and #p==3 and finite(p[1]) and finite(p[2]) and finite(p[3])
end
local function array_ids(a)
    if type(a)~='table' then return false end
    local n=#a
    for k,v in pairs(a) do
        if not finite(k) or k%1~=0 or k<1 or k>n or type(v)~='string' or v=='' then return false end
    end
    for i=1,n do if type(a[i])~='string' or a[i]=='' then return false end end
    return true
end
-- Original fictional world manifest, exact shared Spec #276.
-- Detached data, not a native marker declaration or proof of location.
function M.original_anchors()
    return {
        {object_id='office_entry',object_class='office_entry',position_enu={500232,7400005,101.5}},
        {object_id='unload_point',object_class='unload_point',position_enu={500225,7400002,100.1}},
        {object_id='unload_point_north',object_class='unload_point',position_enu={500440,7400440,100.5}},
        {object_id='wifi_zone_office',object_class='wifi_hotspot',position_enu={500232,7400004,102}},
    }
end
function M.near(position,anchors)
    if not point(position) or type(anchors)~='table' then return nil,'invalid_upload_location' end
    for k,anchor in pairs(anchors) do
        if not finite(k) or k%1~=0 or k<1 or k>#anchors then return nil,'invalid_upload_location' end
        if type(anchor)~='table' or type(anchor.object_class)~='string' or type(anchor.object_id)~='string'
            or not point(anchor.position_enu) then return nil,'invalid_upload_location' end
    end
    for i=1,#anchors do if anchors[i]==nil then return nil,'invalid_upload_location' end end
    for _,anchor in ipairs(anchors) do
        if classes[anchor.object_class] or ids[anchor.object_id] then
            local e=position[1]-anchor.position_enu[1]
            local n=position[2]-anchor.position_enu[2]
            if e*e+n*n<=100 then return true end
        end
    end
    return false
end
-- state_after_clock must come from the server contract machine, not sensor time.
function M.preflight(s)
    if type(s)~='table' or type(s.active_contract)~='boolean' or not array_ids(s.pending_sample_ids)
        or type(s.state_after_clock)~='string' then return nil,'invalid_offload_state' end
    local near,why=M.near(s.position_enu,s.anchors)
    if near==nil then return nil,why end
    if not s.active_contract or not near then return false,'upload_location' end
    if #s.pending_sample_ids==0 then return false,'nothing_to_upload' end
    if s.state_after_clock=='Expirado' then return false,'expired' end
    if not eligible[s.state_after_clock] then return false,'processing_failed' end
    return true,'ready'
end
local function copy(a)
    local out={}
    for i,v in ipairs(a) do out[i]=v end
    return out
end
-- Only supply a status issued by a trusted custody operation. Does not call
-- persistence, change a live resource, register a batch or approve delivery.
function M.transition(s,custody_status)
    local ok,reason=M.preflight(s)
    if ok==nil then return nil,reason end
    if not array_ids(s.protected_sample_ids) or not finite(s.storage_units_used) or s.storage_units_used<0
        or s.storage_units_used%1~=0 or not finite(s.remaining_autonomy_s) or s.remaining_autonomy_s<0
        or type(s.gimbalina_fled)~='boolean' or type(s.gimbalina_has_fled_to_safety)~='boolean' then
        return nil,'invalid_offload_resources'
    end
    local transferred=ok and (custody_status=='Executed' or custody_status=='IdempotentNoOp')
    if ok then reason=transferred and 'uploaded' or 'upload_failed' end
    local out={result=reason,pending_sample_ids=copy(s.pending_sample_ids),
        protected_sample_ids=copy(s.protected_sample_ids),storage_units_used=s.storage_units_used,
        remaining_autonomy_s=s.remaining_autonomy_s,gimbalina_fled=s.gimbalina_fled,pending_transfer_completed=not not transferred}
    if transferred then
        for _,id in ipairs(s.pending_sample_ids) do out.protected_sample_ids[#out.protected_sample_ids+1]=id end
        out.pending_sample_ids={}
        out.storage_units_used=0
        out.gimbalina_fled=s.gimbalina_has_fled_to_safety
    end
    return out
end

