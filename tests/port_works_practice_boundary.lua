local resource = assert(arg[1])
dofile(resource .. '/core/port_works_review.lua')
dofile(resource .. '/core/port_works_transfer.lua')
local messages, command, reviewed, transfers, batches = {}, nil, {}, {}, {}
local a, b, vehicle = {kind='player'}, {kind='player'}, {kind='vehicle'}
local review = GSA.port_works_review.review
GSA.port_works_review.review = function(input)
    reviewed[#reviewed+1] = input
    return review(input)
end
local count = GSA.port_works_review.field_upload_count
GSA.port_works_review.field_upload_count = function(input)
    batches[#batches+1] = input
    return count(input)
end
local advance = GSA.port_works_transfer.advance
GSA.port_works_transfer.advance = function(state, obs)
    local next_state, status, pad = advance(state, obs)
    transfers[#transfers+1] = {status, pad}
    return next_state, status, pad
end
function addCommandHandler(name, handler)
    assert(name == 'gsaworkspractice' and not command)
    command = handler
end
function isElement(p) return p == a or p == b or p == vehicle end
function getElementType(p) return p.kind end
function outputChatBox(text, target)
    assert((target == a or target == b) and #text < 220)
    messages[#messages+1] = {target=target, text=text}
end
function getPlayerAccount() error('practice must not read campaign accounts') end
function setAccountData() error('practice must not write campaign accounts') end
dofile(resource .. '/server/port_works_practice.lua')

local function run(player, count, ...)
    local start, texts = #messages, {}
    command(player, 'gsaworkspractice', ...)
    assert(#messages == start+count)
    for i = start+1, #messages do
        assert(messages[i].target == player)
        texts[#texts+1] = messages[i].text
    end
    return table.concat(texts, '\n')
end
local function must(text, phrase) assert(text:find(phrase, 1, true), text) end

run(false, 0, 'field')
run(vehicle, 0, 'field')
must(run(a, 2), '360 of its 400 cells covered')
must(run(b, 1, 'start'), '[gap|even|office|uncalibrated|field|transfer|moved]')
must(run(a, 1, 'field', 'extra'), '[gap|even|office|uncalibrated|field|transfer|moved]')
assert(#reviewed == 0)
local gap, even = run(a, 2, 'gap'), run(b, 2, 'even')
local office, field = run(a, 2, 'office'), run(b, 2, 'field')
must(gap, 'Covered: 360/400')
must(gap, 'Recollect the south side')
must(even, 'Covered: 360/400')
must(even, 'No campaign credit')
must(office, 'Covered: 400/400')
must(office, 'The cloud passes')
must(office, 'Office-only batch cannot replace')
must(field, 'Covered: 400/400')
must(field, 'No campaign credit')
assert(reviewed[1].covered[1] == 89 and reviewed[2].covered[1] == 90
    and reviewed[3].qualifying_field_uploads == 0 and reviewed[4].qualifying_field_uploads == 1)
assert(run(b, 2, 'gap') == gap and run(a, 2, 'field') == field)
print('GSA_MTA_PORT_WORKS_PRACTICE_PASS private paired coverage and upload witnesses')
local n = #reviewed
local stayed = run(a, 2, 'transfer')
local moved = run(b, 2, 'moved')
must(stayed, '0.50 m/s, the allowed limit')
must(stayed, 'requests a commit')
must(stayed, 'does not protect the batch')
must(moved, 'At 0.51 m/s the transfer is interrupted')
must(moved, 'returns are still pending')
must(moved, 'all four seconds')
assert(#reviewed == n and #transfers == 6)
assert(transfers[1][1] == 'started' and transfers[2][1] == 'running'
    and transfers[3][1] == 'request_commit' and transfers[3][2] == 0)
assert(transfers[4][1] == 'started' and transfers[5][1] == 'running'
    and transfers[6][1] == 'interrupted')
must(run(a, 1, 'transfer', 'extra'), '[gap|even|office|uncalibrated|field|transfer|moved]')
assert(#transfers == 6)
print('GSA_MTA_PORT_WORKS_FIELD_DRILL_PASS')

local before = #batches
local uncalibrated = run(a, 2, 'uncalibrated')
local calibrated = run(b, 2, 'field')
must(uncalibrated, 'Covered: 400/400')
must(uncalibrated, 'qualifying field uploads: 0')
must(uncalibrated, 'rack was not calibrated')
must(calibrated, 'Covered: 400/400')
must(calibrated, 'qualifying field uploads: 1')
local failed, passed = batches[before+1], batches[before+2]
assert(#failed == 2 and #passed == 2 and failed[2].field_pad == passed[2].field_pad)
assert(failed[2].slices[1].ranges_corridor == passed[2].slices[1].ranges_corridor)
assert(failed[2].slices[1].rack_calibrated == false and passed[2].slices[1].rack_calibrated == true)
assert(reviewed[#reviewed-1].eligible_points == reviewed[#reviewed].eligible_points)
assert(reviewed[#reviewed-1].qualifying_field_uploads == 0 and reviewed[#reviewed].qualifying_field_uploads == 1)
print('GSA_MTA_PORT_WORKS_CALIBRATION_DRILL_PASS')
