-- Story HIST-01 synthetic photo custody. Raw protected evidence is an immutable
-- server-owned copy; privacy review is a separate recipe selection.
local A,B,J=GSA.story_survey,GSA.story_bundle,GSA.codec
local S={}
GSA.story_photo_custody=S
local KIND='hist01_protected_photos_v1'
local MAX_BYTES=32768

local function hex(x)
    return type(x)=='string' and #x==64 and x:match('^[a-f0-9]+$')~=nil
end

local function valid(field)
    return type(field)=='table' and pcall(A.restore,field)
end

local function raw_copy(field)
    -- Protect only the original versioned field records, never a recipe
    -- or nested receipt. A subsequent shutter cannot update these bytes.
    return {schema_version=field.schema_version,anchor=field.anchor,dimension=field.dimension,
        interior=field.interior,exposures=field.exposures}
end

function S.seal(field,sha256)
    if not valid(field) or type(sha256)~='function' then return nil,'invalid_field' end
    if #field.exposures==0 then return nil,'no_field_evidence' end
    if field.protection~=nil and not S.open(field,field.protection,sha256) then
        return nil,'invalid_protection'
    end
    local bytes=J.encode({kind=KIND,contract_id=B.contract_id,field=raw_copy(field)})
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
    if not ok or type(packet)~='table' or packet.kind~=KIND or packet.contract_id~=B.contract_id
        or not valid(packet.field) then return nil,'invalid_protection' end
    local protected=packet.field
    if protected.redacted_through~=nil or protected.protection~=nil or protected.spotter_challenge~=nil or protected.lens_obstruction~=nil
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

-- Plan the original vehicle-loss rule for this modeled protected photo prefix.
-- This is a detached recovery candidate, not a native death handler or save.
-- A corrupt protection receipt cannot be treated as a missing receipt.
function S.plan_vehicle_loss(field,sha256)
    if not valid(field) or type(sha256)~='function' then return nil,'invalid_field' end
    local next_field,reason
    if field.protection~=nil then
        next_field,reason=S.open(field,field.protection,sha256)
        if not next_field then return nil,reason end
        next_field.protection=field.protection
    else
        next_field=A.new(field.anchor,field.dimension,field.interior)
    end
    -- S.open decoded the raw packet; still copy the receipt and anchor so
    -- the caller cannot modify the original field through the plan.
    local encoded,bytes=pcall(J.encode,next_field)
    if not encoded then return nil,'invalid_field' end
    local decoded,copy=pcall(J.decode,bytes)
    if not decoded or not valid(copy) then return nil,'invalid_field' end
    next_field=copy
    local lost=#field.exposures-#next_field.exposures
    if not valid(next_field) or lost<0 then return nil,'invalid_field' end
    return {field=next_field,lost_count=lost,protected_count=#next_field.exposures}
end

function S.review(field,protection,sha256,prune_rejected)
    local protected,reason=S.open(field,protection,sha256)
    if not protected then return nil,reason end
    local report=B.report(protected,B.build(protected))
    -- Original Office recipe keeps all unique protected acquisitions by
    -- default. Valid thumbnails already retain their original exposure
    -- indices; pruning changes only the denominator, never custody,
    -- observation coverage, privacy review or the all-rejected fallback.
    local pruned=0
    if prune_rejected==true and report.valid_images>0 then
        pruned=report.images-report.valid_images
        report.images=report.valid_images
        report.valid_image_fraction=1
    end
    return {report=report,protected_count=#protected.exposures,pruned_count=pruned,
        pending_count=#field.exposures-#protected.exposures},nil
end
