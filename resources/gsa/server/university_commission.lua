-- A bounded optional commission. Field collection, protected copy, and
-- Office review, submission and claiming the career award are separate.
local W, J, Field = GSA.sidewalk, GSA.codec, GSA.university_field
local id = 'proc_calcadas_sidewalks_loop_b_3'
local key = 'gsa.university.commission.loop_b_3.v1'
local tell = Field.tell
local University = {}
GSA.university_commission = University

local function encode(account, state)
    local raw = J.encode(state)
    return setAccountData(account, key, raw) and getAccountData(account, key) == raw
end

local function same_site(a, b)
    return a.dimension == b.dimension and a.interior == b.interior
        and J.encode(a.anchor) == J.encode(b.anchor)
end

local function digest(bytes)
    local sha = hash('sha256', bytes)
    if type(sha) == 'string' and #sha == 64 and sha:match('^[0-9a-fA-F]+$') then
        return sha:lower()
    end
end

local function evaluate_copy(bytes)
    local copy = W.restore(J.decode(bytes), id)
    local report = W.report(copy, W.build(copy))
    return report, W.evaluate(report, id)
end

local function submission_for(state, report)
    return {version=1, offer_id=id, protected_sha=state.protected_sha,
        review_policy='mta-sidewalk-inventory-v1', status='accepted',
        feature_ids=report.feature_ids, check_pairs=report.check_pairs}
end

local function award_for(state, report)
    local quote = W.optional_quote(report, id)
    if not quote then return nil end
    return {version=1, policy='mta-sidewalk-on-time-v1', offer_id=id,
        protected_sha=state.protected_sha, coords=quote.coords, xp=quote.xp,
        university_reputation=quote.university_reputation}
end

local function restore(raw)
    local state = J.decode(raw)
    assert(type(state) == 'table' and state.version == 1, 'Unsupported commission save')
    state.field = W.restore(state.field, id)
    if state.protected ~= nil then
        assert(type(state.protected) == 'string' and type(state.protected_sha) == 'string'
            and digest(state.protected) == state.protected_sha, 'Invalid protected receipt')
        local copy = W.restore(J.decode(state.protected), id)
        assert(#copy.exposures > 0 and #copy.exposures <= #state.field.exposures
            and same_site(copy, state.field), 'Protected evidence belongs to another site')
        for i, shot in ipairs(copy.exposures) do
            assert(J.encode(shot) == J.encode(state.field.exposures[i]), 'Protected exposures are not the field prefix')
        end
    else
        assert(state.protected_sha == nil, 'Unexpected protected digest')
    end
    if state.submission ~= nil then
        assert(state.protected ~= nil, 'Submission without protected evidence')
        local report, qc = evaluate_copy(state.protected)
        assert(qc.status == 'approved' and J.encode(state.submission) == J.encode(submission_for(state, report)),
            'Submission receipt does not match approved evidence')
        if state.award ~= nil then
            local expected = award_for(state, report)
            assert(expected and J.encode(state.award) == J.encode(expected), 'Award does not match its approved receipt')
        end
    else
        assert(state.award == nil, 'Award without an approved receipt')
    end
    return state
end

-- The saved award is the credit: balance readers sum it, rather than issuing
-- another mutable account credit that might be repeated after an uncertain save.
function University.earned(account)
    local none = {coords=0, xp=0, university_reputation=0}
    local raw = getAccountData(account, key)
    if not raw then return none end
    local parsed, outer = pcall(J.decode, raw)
    if not parsed or type(outer) ~= 'table' then return nil end
    if outer.award == nil then return none end
    local verified, state = pcall(restore, raw)
    if verified then return state.award end
end

local function at_desk(player, survey)
    if not Field.walking(player) or getElementDimension(player) ~= survey.dimension
            or getElementInterior(player) ~= survey.interior then return false end
    local x, y, z = getElementPosition(player)
    return (x-survey.anchor[1])^2 + (y-survey.anchor[2])^2 <= 2.5^2 and math.abs(z-survey.anchor[3]) <= 1.5
end

local function guide_desk(player, survey)
    if getElementDimension(player) ~= survey.dimension or getElementInterior(player) ~= survey.interior then
        tell(player, 'Return to the original dimension and interior to use the temporary field desk.')
        return
    end
    local x, y = getElementPosition(player)
    tell(player, string.format('Field desk at the setup point: east %.1f m, north %.1f m.',
        survey.anchor[1]-x, survey.anchor[2]-y))
end

local failures = {format_invalid = 'The protected bundle failed format review.',
    privacy_not_redacted = 'Redact the field batch, then offload it again.',
    missing_features = 'Complete both passes on all assigned segments, then offload again.',
    relative_rmse = 'Independent checks failed. Capture both published controls, then offload again.',
    image_quality = 'The protected batch has fewer than 80% usable images.'}

addCommandHandler('gsauniversity', function(player, _, action, option)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    if not action then
        tell(player, 'University optional sidewalk commission: segments 05, 07 and 08. Use /gsauniversity accept to begin.')
        tell(player, 'Commands: status, capture, redact, offload, review, submit, claim. Use the camera on foot.')
        return
    end
    local account = getPlayerAccount(player)
    if not account or isGuestAccount(account) then tell(player, 'Log in to save the commission.'); return end
    local raw = getAccountData(account, key)
    if action == 'accept' then
        if raw then tell(player, 'This commission is already accepted. Use /gsauniversity status.'); return end
        if not Field.walking(player) or getElementInterior(player) ~= 0 then
            tell(player, 'Stand outdoors on clear, level ground to accept the commission.'); return
        end
        local state = {version=1,
            field=W.new({getElementPosition(player)}, getElementDimension(player), getElementInterior(player), id)}
        if not encode(account, state) then tell(player, 'Commission save not verified. Check status before retrying.'); return end
        tell(player, 'Commission accepted. Collect both passes and offload the batch before Office review.')
        Field.status(player, state.field, '/gsauniversity')
        return
    end
    if not raw then
        tell(player, action == 'cancel' and 'No commission to cancel.' or 'Accept this commission with /gsauniversity accept.')
        return
    end
    local ok, state = pcall(restore, raw)
    if not ok then tell(player, 'Could not verify the saved commission. No review or changes were made.'); return end
    if state.submission ~= nil and action ~= 'status' and action ~= 'review' and action ~= 'claim' then
        tell(player, 'This commission was already submitted. Its accepted evidence is read-only.')
        return
    end
    if action == 'cancel' then
        if option ~= 'confirm' then tell(player, 'Use /gsauniversity cancel confirm to remove this commission.'); return end
        if setAccountData(account, key, false) and not getAccountData(account, key) then tell(player, 'Commission cleared.')
        else tell(player, 'Cancellation could not be verified. Check status.'); end
        return
    end
    local field = state.field
    if action == 'status' then
        Field.status(player, field, '/gsauniversity')
        local copy = state.protected and W.restore(J.decode(state.protected), id)
        tell(player, string.format('Protected exposures: %d; field exposures: %d.', copy and #copy.exposures or 0, #field.exposures))
        if state.award then
            tell(player, string.format('Career award recorded: %d Coords, %d XP and %d University reputation.',
                state.award.coords, state.award.xp, state.award.university_reputation))
        elseif state.submission then
            tell(player, 'Submission accepted. Receipt saved; use /gsauniversity claim at the desk.')
        else guide_desk(player, field) end
    elseif action == 'claim' then
        if not at_desk(player, field) then guide_desk(player, field); return end
        if not state.submission then tell(player, 'Submit an approved batch before claiming a career award.'); return end
        if state.award then tell(player, 'This University award was already claimed. No extra credit.'); return end
        local report = evaluate_copy(state.protected)
        state.award = award_for(state, report)
        if not state.award then tell(player, 'The approved receipt could not be quoted. No career award issued.'); return end
        if not encode(account, state) then tell(player, 'Career award save was not verified. Check status before retrying.'); return end
        tell(player, string.format('Career award recorded: %d Coords, %d XP and %d University reputation.',
            state.award.coords, state.award.xp, state.award.university_reputation))
    elseif action == 'capture' then
        Field.capture(player, field, function(updated)
            state.field = updated
            return encode(account, state)
        end, '/gsauniversity')
    elseif action == 'redact' then
        local count = #field.exposures
        if count == 0 then tell(player, 'Collect images before reviewing privacy.'); return end
        if field.redacted_through == count then tell(player, 'Current field images are already reviewed.'); return end
        field.redacted_through = count
        tell(player, encode(account, state) and 'Field copies redacted. Offload to change the protected batch.'
            or 'Privacy review save was not verified. Check status.')
    elseif action == 'offload' then
        if not at_desk(player, field) then guide_desk(player, field); return end
        if #field.exposures == 0 then tell(player, 'No field exposures to protect.'); return end
        local copy = J.encode(field)
        if copy == state.protected then tell(player, 'This exact batch is already protected.'); return end
        local sha = digest(copy)
        if not sha then tell(player, 'Could not checksum the field copy. The prior batch was kept.'); return end
        state.protected, state.protected_sha = copy, sha
        tell(player, encode(account, state) and 'Protected copy verified. Offload is not Office approval.'
            or 'Offload was not verified. Check status; no approval or payment was issued.')
    elseif action == 'review' or action == 'submit' then
        if not at_desk(player, field) then guide_desk(player, field); return end
        if not state.protected then tell(player, 'Offload first. Office review never uses unprotected field evidence.'); return end
        local report, qc = evaluate_copy(state.protected)
        if qc.status ~= 'approved' then
            tell(player, failures[qc.reason] or 'Protected Office review did not pass.')
            return
        end
        if action == 'review' then
            tell(player, string.format('Protected Office review passed: %d segments, relative RMSE %.3f m. No payout or story credit.',
                report.feature_count, report.relative_rmse_m))
            local quote = W.optional_quote(report, id)
            if quote then tell(player, string.format('MTA quality quote: %d Coords, %d XP and %d University reputation. No time bonus or penalty.',
                quote.coords, quote.xp, quote.university_reputation)) end
            return
        end
        state.submission = submission_for(state, report)
        if not encode(account, state) then tell(player, 'Submission save was not verified. Check status before retrying.'); return end
        tell(player, 'Submission accepted. The receipt names the protected batch. Use /gsauniversity claim to record the career award.')
    else
        tell(player, 'Use /gsauniversity to see the commission controls.')
    end
end)
