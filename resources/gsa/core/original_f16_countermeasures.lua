-- Prepared original F16 nonviolent attention and community authorization reference.
-- No service execution, ledger, skill progression, encounter or territory mutation.
GSA = GSA or {}
local F = {}
GSA.originalF16Reference = F

local function boolean_fields(input,fields)
    if type(input)~='table' then return false end
    for _,key in ipairs(fields) do if type(input[key])~='boolean' then return false end end
    return true
end
local function rank(n)
    return type(n)=='number' and n>=0 and n<=2147483647 and n==math.floor(n)
end

function F.attention(input)
    if not boolean_fields(input,{'escort_active','disguise_active','disguise_broken',
        'offpeak_active','community_authorization_active','calm_protection_active'}) then return nil end
    local suppress=input.calm_protection_active or input.community_authorization_active
    local mult=1
    if input.escort_active then mult=mult*0.5 end
    if input.disguise_active and not input.disguise_broken then mult=mult*0.5 end
    if input.offpeak_active then mult=mult*0.5 end
    return {attention_gain_multiplier=suppress and 0 or math.max(0.25,mult),suppress_threats=suppress}
end

function F.authorization(input)
    if type(input)~='table' or type(input.counterpart_id)~='string' or not input.counterpart_id:find('%S') then return nil end
    local ok,service=false,false
    local reason
    if input.counterpart_id~='associacao_bairro' then
        reason='authorization.error.bribery_not_allowed'
    elseif not rank(input.negotiation_rank) or not rank(input.required_hostility_rank) then
        return nil
    elseif input.negotiation_rank<input.required_hostility_rank then
        reason='authorization.error.negotiation_skill_insufficient'
    elseif type(input.calm_protection_active)~='boolean' then
        return nil
    elseif input.calm_protection_active then
        ok=true
        reason='calm.zero_fee'
    else
        if type(input.prepared_service_succeeded)~='boolean' then return nil end
        service=true
        ok=input.prepared_service_succeeded
        if ok then
            reason='authorization.community_granted'
        elseif input.prepared_service_rejection_reason==GSA.codec.null then
            reason='ledger.error.insufficient_funds'
        elseif type(input.prepared_service_rejection_reason)=='string' then
            reason=input.prepared_service_rejection_reason
        else
            return nil
        end
    end
    return {succeeded=ok,community_authorization_granted=ok,reason_key=reason,service_consulted=service}
end
