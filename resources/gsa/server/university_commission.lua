-- A bounded optional commission. Field collection, protected copy, and
-- Office review are separate actions; career settlement is not enabled yet.
local W, J, Field = GSA.sidewalk, GSA.codec, GSA.university_field
local id = 'proc_calcadas_sidewalks_loop_b_3'
local key = 'gsa.university.commission.loop_b_3.v1'
local tell = Field.tell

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
    return state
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
        tell(player, 'Commands: status, capture, redact, offload, review. Use the camera on foot; career payment is not enabled.')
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
    if action == 'cancel' then
        if option ~= 'confirm' then tell(player, 'Use /gsauniversity cancel confirm to remove this commission.'); return end
        if not raw then tell(player, 'No commission to cancel.'); return end
        if setAccountData(account, key, false) and not getAccountData(account, key) then tell(player, 'Commission cleared.')
        else tell(player, 'Cancellation could not be verified. Check status.'); end
        return
    end
    if not raw then tell(player, 'Accept this commission with /gsauniversity accept.'); return end
    local ok, state = pcall(restore, raw)
    if not ok then tell(player, 'Could not verify the saved commission. No review or changes were made.'); return end
    local field = state.field
    if action == 'status' then
        Field.status(player, field, '/gsauniversity')
        local copy = state.protected and W.restore(J.decode(state.protected), id)
        tell(player, string.format('Protected exposures: %d; field exposures: %d.', copy and #copy.exposures or 0, #field.exposures))
        guide_desk(player, field)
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
    elseif action == 'review' then
        if not at_desk(player, field) then guide_desk(player, field); return end
        if not state.protected then tell(player, 'Offload first. Office review never uses unprotected field evidence.'); return end
        local copy = W.restore(J.decode(state.protected), id)
        local report = W.report(copy, W.build(copy))
        local qc = W.evaluate(report, id)
        if qc.status == 'approved' then
            tell(player, string.format('Protected Office review passed: %d segments, relative RMSE %.3f m. No payout or story credit.',
                report.feature_count, report.relative_rmse_m))
        else
            tell(player, failures[qc.reason] or 'Protected Office review did not pass.')
        end
    else
        tell(player, 'Use /gsauniversity to see the commission controls.')
    end
end)
