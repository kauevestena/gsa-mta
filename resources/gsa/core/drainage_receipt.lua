-- Pure receipt logic. Only the future paid server adapter may supply a
-- durable paid assignment and verified connected-play clock to these APIs.
local Clock,D,J=GSA.optional_contract_clock,GSA.drainage,GSA.codec
local R={}
GSA.drainage_receipt=R
local EVIDENCE='city_hall_paid_evidence_v1'
local RECEIPT='city_hall_paid_receipt_v1'

local function token(s)
    return type(s)=='string' and #s>0 and #s<=96 and s:match('^[%w_%-]+$')~=nil
end

local function good_hex(s)
    return type(s)=='string' and #s==64 and s:match('^[a-f0-9]+$')~=nil
end

local function scope(assignment)
    return type(assignment)=='table' and assignment.version==1
        and token(assignment.career_id) and token(assignment.assignment_id)
        and D.optional_offer(assignment.offer_id) or nil
end

local function same_site(a,b)
    return a.dimension==b.dimension and a.interior==b.interior and J.encode(a.anchor)==J.encode(b.anchor)
end

local function inspect(assignment,protected,sha256)
    local offer=scope(assignment)
    if not offer or type(protected)~='string' or #protected>32768 or type(sha256)~='function' then
        return nil,'invalid_protection'
    end
    local ok,copy=pcall(J.decode,protected)
    if not ok or type(copy)~='table' or copy.kind~=EVIDENCE or copy.career_id~=assignment.career_id
        or copy.assignment_id~=assignment.assignment_id or copy.offer_id~=assignment.offer_id then
        return nil,'wrong_paid_assignment'
    end
    local valid,field=pcall(D.restore,copy.field,offer.variant,offer.id)
    local source_ok,source=pcall(D.restore,assignment.field,offer.variant,offer.id)
    if not valid or not source_ok or not same_site(field,source)
        or #field.exposures==0 or #field.exposures>#source.exposures then return nil,'invalid_protection' end
    for i,shot in ipairs(field.exposures) do
        if J.encode(shot)~=J.encode(source.exposures[i]) then return nil,'invalid_protection' end
    end
    local seal=sha256(protected)
    if not good_hex(seal) then return nil,'invalid_protection' end
    local report=D.report(field,D.build(field))
    return {offer=offer,seal=seal,report=report,qc=D.evaluate_optional(report,offer.id)}
end

function R.seal(assignment,sha256)
    local offer=scope(assignment)
    if not offer or type(sha256)~='function' then return nil,'invalid_assignment' end
    local ok,field=pcall(D.restore,assignment.field,offer.variant,offer.id)
    if not ok or #field.exposures==0 then return nil,'no_field_evidence' end
    local bytes=J.encode({kind=EVIDENCE,career_id=assignment.career_id,assignment_id=assignment.assignment_id,
        offer_id=offer.id,field=field})
    if #bytes>32768 then return nil,'invalid_protection' end
    local digest=sha256(bytes)
    if not good_hex(digest) then return nil,'invalid_protection' end
    return {bytes=bytes,digest=digest}
end

function R.review(assignment,protection,sha256)
    if type(protection)~='table' or not good_hex(protection.digest) then return nil,'invalid_protection' end
    local candidate,reason=inspect(assignment,protection.bytes,sha256)
    if not candidate then return nil,reason end
    if candidate.seal~=protection.digest then return nil,'invalid_protection' end
    return candidate
end

function R.quote(assignment,protection,sha256)
    local candidate,reason=R.review(assignment,protection,sha256)
    if not candidate then return nil,reason end
    if candidate.qc.status~='approved' then return nil,'review_required' end
    local elapsed=Clock.game_seconds(assignment.clock)
    if elapsed==nil then return nil,'invalid_clock' end
    local credit,why=D.optional_quote(candidate.report,candidate.offer.id,elapsed)
    if not credit then return nil,why end
    return {schema=RECEIPT,career_id=assignment.career_id,assignment_id=assignment.assignment_id,
        offer_id=candidate.offer.id,protected_sha256=candidate.seal,elapsed_game_seconds=elapsed,
        credit=credit}
end

function R.verify(assignment,protection,expected,sha256)
    if type(expected)~='table' then return nil end
    local rebuilt=R.quote(assignment,protection,sha256)
    local ok,saved=pcall(J.encode,expected)
    if not rebuilt or not ok or saved~=J.encode(rebuilt) then return nil end
    return rebuilt.credit
end

-- One offer contributes at most one verified receipt in the career
-- namespace. This sums existing receipts; it issues no second balance write.
function R.earned(career_id,records,sha256)
    if not token(career_id) or type(records)~='table' or #records>4 then return nil end
    local total={coords=0,xp=0,city_hall_reputation=0}
    local seen,count={},0
    for i,record in pairs(records) do
        if type(i)~='number' or i<1 or i%1~=0 or i>#records or type(record)~='table'
            or not scope(record.assignment) or record.assignment.career_id~=career_id
            or seen[record.assignment.offer_id] then return nil end
        local credit=R.verify(record.assignment,record.protection,record.receipt,sha256)
        if not credit then return nil end
        seen[record.assignment.offer_id]=true
        count=count+1
        for key,value in pairs(total) do total[key]=value+credit[key] end
    end
    return count==#records and total or nil
end
