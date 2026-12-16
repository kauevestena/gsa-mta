local resource = assert(arg[1])
dofile(resource .. '/core/port_works_review.lua')
local messages, command, reviewed = {}, nil, {}
local a, b, vehicle = {kind='player'}, {kind='player'}, {kind='vehicle'}
local review = GSA.port_works_review.review
GSA.port_works_review.review = function(input)
    reviewed[#reviewed+1] = input
    return review(input)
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
must(run(b, 1, 'start'), '[gap|even|office|field]')
must(run(a, 1, 'field', 'extra'), '[gap|even|office|field]')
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
