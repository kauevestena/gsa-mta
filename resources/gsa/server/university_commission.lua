-- Source-pinned optional sidewalk commissions. Field collection, protected copy, and
-- Office review, submission and claiming the career award are separate.
local W, J, Field = GSA.sidewalk, GSA.codec, GSA.university_field
local offers = {
    {seed='3', id='proc_calcadas_sidewalks_loop_b_3', key='gsa.university.commission.loop_b_3.v1'},
    {seed='7', id='proc_calcadas_sidewalks_loop_b_7', key='gsa.university.commission.loop_b_7.v1'},
    {seed='2', id='proc_calcadas_sidewalks_loop_a_2', key='gsa.university.commission.loop_a_2.v1', bicycle=true},
    {seed='8', id='proc_calcadas_sidewalks_loop_a_8', key='gsa.university.commission.loop_a_8.v1', bicycle=true},
    {seed='1', id='proc_calcadas_sidewalks_loop_b_1', key='gsa.university.commission.loop_b_1.v1'},
    {seed='5', id='proc_calcadas_sidewalks_loop_b_5', key='gsa.university.commission.loop_b_5.v1'},
    {seed='14', id='proc_calcadas_sidewalks_loop_a_14', key='gsa.university.commission.loop_a_14.v1', bicycle=true},
    {seed='17', id='proc_calcadas_sidewalks_loop_b_17', key='gsa.university.commission.loop_b_17.v1'},
    {seed='32', id='proc_calcadas_sidewalks_loop_a_32', key='gsa.university.commission.loop_a_32.v1', bicycle=true},
    {seed='62', id='proc_calcadas_sidewalks_loop_a_62', key='gsa.university.commission.loop_a_62.v1', bicycle=true},
}
local by_seed = {}
for _, offer in ipairs(offers) do by_seed[offer.seed] = offer end
local tell = Field.tell
local University = {}
GSA.university_commission = University

local function encode(account, key, state)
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

local function evaluate_copy(bytes, id)
    local copy = W.restore(J.decode(bytes), id)
    local report = W.report(copy, W.build(copy))
    return report, W.evaluate(report, id)
end

local function submission_for(state, report, id)
    return {version=1, offer_id=id, protected_sha=state.protected_sha,
        review_policy='mta-sidewalk-inventory-v1', status='accepted',
        feature_ids=report.feature_ids, check_pairs=report.check_pairs}
end

local function award_for(state, report, id)
    local quote = W.optional_quote(report, id)
    if not quote then return nil end
    return {version=1, policy='mta-sidewalk-on-time-v1', offer_id=id,
        protected_sha=state.protected_sha, coords=quote.coords, xp=quote.xp,
        university_reputation=quote.university_reputation}
end

local function restore(raw, id)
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
        local report, qc = evaluate_copy(state.protected, id)
        assert(qc.status == 'approved' and J.encode(state.submission) == J.encode(submission_for(state, report, id)),
            'Submission receipt does not match approved evidence')
        if state.award ~= nil then
            local expected = award_for(state, report, id)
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
    local total = {coords=0, xp=0, university_reputation=0}
    for _, offer in ipairs(offers) do
        local raw = getAccountData(account, offer.key)
        if raw then
            local parsed, outer = pcall(J.decode, raw)
            if not parsed or type(outer) ~= 'table' then return nil end
            if outer.award ~= nil then
                local verified, state = pcall(restore, raw, offer.id)
                if not verified then return nil end
                for value, sum in pairs(total) do total[value] = sum + state.award[value] end
            end
        end
    end
    return total
end

-- A submitted award that has not been claimed still occupies the paid
-- slot. Verify records instead of inferring activity from an account key.
function University.active_paid(account)
    if not account or isGuestAccount(account) then return nil end
    local active = false
    for _, offer in ipairs(offers) do
        local raw = getAccountData(account, offer.key)
        if raw then
            local ok, state = pcall(restore, raw, offer.id)
            if not ok then return nil end
            if not state.award then active = true end
        end
    end
    return active
end

local function in_desk_reach(player, survey)
    local x, y, z = getElementPosition(player)
    return (x-survey.anchor[1])^2 + (y-survey.anchor[2])^2 <= 2.5^2 and math.abs(z-survey.anchor[3]) <= 1.5
end

local function at_desk(player, survey)
    return Field.walking(player) and getElementDimension(player) == survey.dimension
        and getElementInterior(player) == survey.interior and in_desk_reach(player, survey)
end

local function guide_desk(player, survey)
    if getElementDimension(player) ~= survey.dimension or getElementInterior(player) ~= survey.interior then
        tell(player, 'Return to the original dimension and interior to use the temporary field desk.')
        return
    end
    if in_desk_reach(player, survey) and getPedOccupiedVehicle(player) then
        tell(player, 'You are at the field desk. Get off the vehicle and retry on foot.')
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

-- The board reads the same protected award and submission receipts as
-- the wallet. It neither creates an assignment nor prepares a payout.
local function show_career_status(player)
    local account = getPlayerAccount(player)
    if not account or isGuestAccount(account) then
        tell(player, 'Log in to see your University commission status.')
        return
    end
    local paid, active, submitted, amount = {}, {}, {}, 0
    for _, offer in ipairs(offers) do
        local raw = getAccountData(account, offer.key)
        if raw then
            local ok, state = pcall(restore, raw, offer.id)
            if not ok then
                tell(player, 'University records could not be verified; no paid total is shown.')
                return
            end
            if state.award then
                paid[#paid+1] = tonumber(offer.seed)
                amount = amount + state.award.coords
            elseif state.submission then
                submitted[#submitted+1] = tonumber(offer.seed)
            else
                active[#active+1] = tonumber(offer.seed)
            end
        end
    end
    local function labels(rows)
        table.sort(rows)
        return table.concat(rows, ', ')
    end
    tell(player, string.format('Verified University payments: %d Coords. Paid seeds: %s.',
        amount, #paid > 0 and labels(paid) or 'none'))
    if #active > 0 then
        tell(player, 'In progress: seed ' .. labels(active) .. '. Use /gsauniversity <seed> status.')
    end
    if #submitted > 0 then
        tell(player, 'Submitted, not paid: seed ' .. labels(submitted) .. '. Claim at your original field desk.')
    end
end

addCommandHandler('gsauniversity', function(player, _, action, option, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local offer, command = offers[1], '/gsauniversity'
    if by_seed[action] then
        offer = by_seed[action]
        command = command .. ' ' .. action
        action, option = option, extra
    elseif action and action:match('^%d+$') then
        tell(player, 'Playable offers: 1, 3, 5, 7 and 17 on foot; 2, 8, 14, 32 and 62 on your owned bicycle.')
        return
    end
    if not action or action == 'offers' then
        tell(player, 'University optional sidewalk commission: Loop B seed 3 surveys 05, 07, 08; seed 7 also surveys 06.')
        tell(player, 'Use /gsauniversity accept for seed 3 or /gsauniversity 7 accept for seed 7. Each has its own field desk and receipt.')
        tell(player, 'Loop A seed 2 surveys 01, 02, 04; seed 8 also surveys 03. Accept and capture on your owned bicycle.')
        tell(player, 'More Loop B offers on foot: seed 1 (06/07/08), 5 (05/06/08), 17 (05/06/07).')
        tell(player, 'More Loop A offers on your bicycle: seed 14 (01/03/04), 32 (02/03/04), 62 (01/02/03).')
        tell(player, 'Commands: status, capture, redact, offload, review, submit, claim.')
        show_career_status(player)
        return
    end
    local id, key = offer.id, offer.key
    local account = getPlayerAccount(player)
    if not account or isGuestAccount(account) then tell(player, 'Log in to save the commission.'); return end
    local raw = getAccountData(account, key)
    if action == 'accept' then
        local bus=GSA.bus_assignment_host
        if bus and bus.active_for_account(account)~=false then
            tell(player,'Finish the active Bus Corridor assignment or verify its saved record before accepting paid work.')
            return
        end
        if raw then tell(player, 'This commission is already accepted. Use ' .. command .. ' status.'); return end
        -- The original city holds only one active contract. Keep that
        -- boundary between these optional offers without changing story state.
        for _, other in ipairs(offers) do
            if other ~= offer then
                local previous = getAccountData(account, other.key)
                if previous then
                    local valid, draft = pcall(restore, previous, other.id)
                    if not valid then tell(player, 'Could not verify the other University commission.'); return end
                    if not draft.award then
                        tell(player, 'Finish or cancel the active University commission before accepting another.')
                        return
                    end
                end
            end
        end
        -- Both paid boards share the original city's single active job.
        -- Only acceptance is gated; legacy assignments can still finish.
        local city = GSA.drainage_commission
        local busy = city and city.active_paid and city.active_paid(account)
        if busy ~= false then
            tell(player, busy and 'Finish or cancel your active paid City Hall job first. Use /gsacitydrain status.'
                or 'Could not verify paid City Hall work. No commission was started.')
            return
        end
        local platform = player
        local dimension, interior = getElementDimension(player), getElementInterior(player)
        if offer.bicycle then
            platform = Field.ridden_bicycle(player)
            if not platform or getElementDimension(platform) ~= dimension
                    or getElementInterior(platform) ~= interior or interior ~= 0 then
                tell(player, 'Ride your owned campaign bicycle outdoors to accept Loop A.'); return
            end
        elseif not Field.walking(player) or interior ~= 0 then
            tell(player, 'Stand outdoors on clear, level ground to accept the commission.'); return
        end
        local state = {version=1,
            field=W.new({getElementPosition(platform)}, dimension, interior, id)}
        if getPlayerAccount(player)~=account or (bus and bus.active_for_account(account)~=false) then
            tell(player,'Contract eligibility changed. No commission was started.');return
        end
        if not encode(account, key, state) then tell(player, 'Commission save not verified. Check status before retrying.'); return end
        tell(player, 'Commission accepted. Collect both passes and offload the batch before Office review.')
        Field.status(player, state.field, command)
        return
    end
    if not raw then
        tell(player, action == 'cancel' and 'No commission to cancel.' or 'Accept this commission with ' .. command .. ' accept.')
        return
    end
    local ok, state = pcall(restore, raw, id)
    if not ok then tell(player, 'Could not verify the saved commission. No review or changes were made.'); return end
    if state.submission ~= nil and action ~= 'status' and action ~= 'review' and action ~= 'claim' then
        tell(player, 'This commission was already submitted. Its accepted evidence is read-only.')
        return
    end
    if action == 'cancel' then
        if option ~= 'confirm' then tell(player, 'Use ' .. command .. ' cancel confirm to remove this commission.'); return end
        if setAccountData(account, key, false) and not getAccountData(account, key) then tell(player, 'Commission cleared.')
        else tell(player, 'Cancellation could not be verified. Check status.'); end
        return
    end
    local field = state.field
    if action == 'status' then
        Field.status(player, field, command)
        local copy = state.protected and W.restore(J.decode(state.protected), id)
        tell(player, string.format('Protected exposures: %d; field exposures: %d.', copy and #copy.exposures or 0, #field.exposures))
        if state.award then
            tell(player, string.format('Career award recorded: %d Coords, %d XP and %d University reputation.',
                state.award.coords, state.award.xp, state.award.university_reputation))
        elseif state.submission then
            tell(player, 'Submission accepted. Receipt saved; use ' .. command .. ' claim at the desk.')
        else guide_desk(player, field) end
    elseif action == 'claim' then
        if not at_desk(player, field) then guide_desk(player, field); return end
        if not state.submission then tell(player, 'Submit an approved batch before claiming a career award.'); return end
        if state.award then tell(player, 'This University award was already claimed. No extra credit.'); return end
        local report = evaluate_copy(state.protected, id)
        state.award = award_for(state, report, id)
        if not state.award then tell(player, 'The approved receipt could not be quoted. No career award issued.'); return end
        if not encode(account, key, state) then tell(player, 'Career award save was not verified. Check status before retrying.'); return end
        tell(player, string.format('Career award recorded: %d Coords, %d XP and %d University reputation.',
            state.award.coords, state.award.xp, state.award.university_reputation))
    elseif action == 'capture' then
        Field.capture(player, field, function(updated)
            state.field = updated
            return encode(account, key, state)
        end, command, offer.bicycle)
    elseif action == 'redact' then
        local count = #field.exposures
        if count == 0 then tell(player, 'Collect images before reviewing privacy.'); return end
        if field.redacted_through == count then tell(player, 'Current field images are already reviewed.'); return end
        field.redacted_through = count
        tell(player, encode(account, key, state) and 'Field copies redacted. Offload to change the protected batch.'
            or 'Privacy review save was not verified. Check status.')
    elseif action == 'offload' then
        if not at_desk(player, field) then guide_desk(player, field); return end
        if #field.exposures == 0 then tell(player, 'No field exposures to protect.'); return end
        local copy = J.encode(field)
        if copy == state.protected then tell(player, 'This exact batch is already protected.'); return end
        local sha = digest(copy)
        if not sha then tell(player, 'Could not checksum the field copy. The prior batch was kept.'); return end
        state.protected, state.protected_sha = copy, sha
        tell(player, encode(account, key, state) and 'Protected copy verified. Offload is not Office approval.'
            or 'Offload was not verified. Check status; no approval or payment was issued.')
    elseif action == 'review' or action == 'submit' then
        if not at_desk(player, field) then guide_desk(player, field); return end
        if not state.protected then tell(player, 'Offload first. Office review never uses unprotected field evidence.'); return end
        local report, qc = evaluate_copy(state.protected, id)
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
        state.submission = submission_for(state, report, id)
        if not encode(account, key, state) then tell(player, 'Submission save was not verified. Check status before retrying.'); return end
        tell(player, 'Submission accepted. The receipt names the protected batch. Use ' .. command .. ' claim to record the career award.')
    else
        tell(player, 'Use /gsauniversity to see the commission controls.')
    end
end)
