-- Story HIST-04 custody: immutable active-contract snapshot; the adapter's
-- separate control observations only affect review after explicit offload.
-- Preserve the adapter's existing spacing fit and image fraction.
local A,J=GSA.signs,GSA.codec
local C={}
GSA.signs_story_custody=C
local KIND='hist04_protected_photos_v1'
local MAX_BYTES=32768
local function hex(x)
    return type(x)=='string' and #x==64 and x:match('^[a-f0-9]+$')~=nil
end
local function valid(field)
    return type(field)=='table' and field.offer_id==nil and pcall(A.restore,field)
end
local function raw_copy(field)
    return {schema_version=field.schema_version,anchor=field.anchor,dimension=field.dimension,
        interior=field.interior,exposures=field.exposures}
end
function C.seal(field,sha256)
    if not valid(field) or type(sha256)~='function' then return nil,'invalid_field' end
    if #field.exposures==0 then return nil,'no_field_evidence' end
    local bytes=J.encode({kind=KIND,contract_id=A.contract_id,field=raw_copy(field)})
    if #bytes>MAX_BYTES then return nil,'invalid_protection' end
    local digest=sha256(bytes)
    if not hex(digest) then return nil,'invalid_protection' end
    return {bytes=bytes,digest=digest}
end
function C.open(field,protection,sha256)
    if protection==nil then return nil,'offload_first' end
    if not valid(field) or type(protection)~='table' or type(sha256)~='function'
        or type(protection.bytes)~='string' or #protection.bytes>MAX_BYTES or not hex(protection.digest)
        or sha256(protection.bytes)~=protection.digest then return nil,'invalid_protection' end
    local ok,packet=pcall(J.decode,protection.bytes)
    if not ok or type(packet)~='table' or packet.kind~=KIND or packet.contract_id~=A.contract_id
        or not valid(packet.field) then return nil,'invalid_protection' end
    local protected=packet.field
    if protected.redacted_through~=nil or protected.protection~=nil
        or protected.dimension~=field.dimension or protected.interior~=field.interior
        or J.encode(protected.anchor)~=J.encode(field.anchor)
        or #protected.exposures==0 or #protected.exposures>#field.exposures then
        return nil,'invalid_protection'
    end
    for i,shot in ipairs(protected.exposures) do
        if J.encode(shot)~=J.encode(field.exposures[i]) then return nil,'invalid_protection' end
    end
    protected.redacted_through=math.min(field.redacted_through or 0,#protected.exposures)
    return protected
end
function C.review(field,protection,sha256,prune_rejected)
    local protected,reason=C.open(field,protection,sha256)
    if not protected then return nil,reason end
    local report=A.report(protected,A.build(protected))
    -- Retain the separate published-control model and its independent
    -- relative checks. Only rejected sign frames leave the denominator.
    local pruned=0
    if prune_rejected==true and report.usable_images>0 then
        pruned=report.images-report.usable_images
        report.images=report.usable_images
        report.valid_image_fraction=1
    end
    return {report=report,protected_count=#protected.exposures,pruned_count=pruned,
        pending_count=#field.exposures-#protected.exposures},nil
end
