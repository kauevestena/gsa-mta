-- Story HIST-02 photo custody. Raw protected evidence is an immutable
-- server-owned copy; privacy review is a separate recipe selection.
local D,J=GSA.drainage,GSA.codec
local S={}
GSA.drainage_story_custody=S
local KIND='hist02_protected_photos_v1'
local MAX_BYTES=32768

local function hex(x)
    return type(x)=='string' and #x==64 and x:match('^[a-f0-9]+$')~=nil
end

local function valid(field)
    return type(field)=='table' and field.offer_id==nil and
        (field.variant=='ordinary' or field.variant=='calm') and pcall(D.restore,field,field.variant)
end

local function raw_copy(field)
    -- Select only the versioned raw field properties. Never nest the protected
    -- copy inside itself or freeze a later privacy recipe as raw evidence.
    return {schema_version=field.schema_version,anchor=field.anchor,dimension=field.dimension,
        interior=field.interior,variant=field.variant,weather_model=field.weather_model,
        exposure=field.exposures[#field.exposures] and field.exposures[#field.exposures].exposure or field.exposure,exposures=field.exposures}
end

function S.seal(field,sha256)
    if not valid(field) or type(sha256)~='function' then return nil,'invalid_field' end
    if #field.exposures==0 then return nil,'no_field_evidence' end
    local bytes=J.encode({kind=KIND,contract_id=D.contract_id,field=raw_copy(field)})
    if #bytes>MAX_BYTES then return nil,'invalid_protection' end
    local digest=sha256(bytes)
    if not hex(digest) then return nil,'invalid_protection' end
    return {bytes=bytes,digest=digest}
end

function S.open(field,protection,sha256)
    if protection==nil then return nil,'offload_first' end
    if not valid(field) or type(protection)~='table' or type(sha256)~='function'
        or type(protection.bytes)~='string' or #protection.bytes>MAX_BYTES or not hex(protection.digest)
        or sha256(protection.bytes)~=protection.digest then return nil,'invalid_protection' end
    local ok,packet=pcall(J.decode,protection.bytes)
    if not ok or type(packet)~='table' or packet.kind~=KIND or packet.contract_id~=D.contract_id
        or not valid(packet.field) then return nil,'invalid_protection' end
    local protected=packet.field
    if protected.redacted_through~=nil or protected.protection~=nil
        or protected.variant~=field.variant or protected.weather_model~=field.weather_model
        or protected.dimension~=field.dimension or protected.interior~=field.interior
        or J.encode(protected.anchor)~=J.encode(field.anchor)
        or #protected.exposures==0 or #protected.exposures>#field.exposures then
        return nil,'invalid_protection'
    end
    for i,shot in ipairs(protected.exposures) do
        if J.encode(shot)~=J.encode(field.exposures[i]) then return nil,'invalid_protection' end
    end
    -- Redaction refers to the current reviewed ID prefix, never alters the
    -- bytes of the protected raw capture or admits pending photographs.
    protected.redacted_through=math.min(field.redacted_through or 0,#protected.exposures)
    return protected
end

function S.review(field,protection,sha256)
    local protected,reason=S.open(field,protection,sha256)
    if not protected then return nil,reason end
    local report,frames=D.report(protected,D.build(protected),true)
    return {report=report,frames=frames,protected_count=#protected.exposures,
        pending_count=#field.exposures-#protected.exposures},nil
end
