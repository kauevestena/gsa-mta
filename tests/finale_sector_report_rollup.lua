local root, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(root..'/core/codec.lua')
dofile(root..'/core/finale_sector_review.lua')
local J, F = GSA.codec, GSA.finale_sector_review

local function read(path)
    local f = assert(io.open(path,'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local function decode_metrics(rows)
    local out = {}
    for i, row in ipairs(rows) do
        out[i] = {name=row[1], status=row[2]}
        if row[3] ~= J.null then out[i].value = row[3] end
    end
    return out
end

local function compare(got, want)
    assert(#got.metrics == #want.metric_rows, 'wrong metric count')
    for i, row in ipairs(want.metric_rows) do
        local actual = got.metrics[i]
        assert(actual.name == row[1] and actual.sector_id == 'final_sector_'..row[2]
            and actual.status == row[3] and (actual.value or J.null) == row[4], 'wrong row '..row[1])
    end
    assert(J.encode(got.reasons) == J.encode(want.reasons), 'reason order')
    assert(J.encode(got.areas) == J.encode(want.areas), 'recollection order')
end

local source, target = read(inputs),read(expected)
local prepared = {}
for i, report in ipairs(source.prepared_reports) do
    assert(source.layout[i] == report.sector)
    prepared[i] = {id='final_sector_'..report.sector,
        cloud_metrics=decode_metrics(report.cloud), pavement_metrics=decode_metrics(report.pavement),
        reasons=report.reasons, areas=report.areas}
end
assert(source.format_metric_failure == J.null)
compare(F.summarize(prepared,source.upload_metric_failure,nil),target)
local reversed = {}
for i=1,#prepared do reversed[i] = prepared[#prepared-i+1] end
compare(F.summarize(reversed,source.upload_metric_failure,nil),target)
-- Synthetic prepared status witness: numeric magnitude cannot promote a passed row.
prepared[1].cloud_metrics[1].value = .01
compare(F.summarize(prepared,source.upload_metric_failure,nil),target)
-- Repeated area records remain separate; format reason appends after upload.
prepared[4].areas[#prepared[4].areas+1] = prepared[1].areas[1]
target.areas[#target.areas+1] = target.areas[1]
target.reasons[#target.reasons+1] = 'cq.failure.format_valid'
compare(F.summarize(prepared,source.upload_metric_failure,'cq.failure.format_valid'),target)
print('GSA_MTA_FINALE_OFFICE_ROLLUP_PASS stable metrics, reasons and recollection order')

-- Select the actual chat command and compare against pinned limiting rows.
local handler,chat=nil,{}
local alice,bob,car={kind='player'},{kind='player'},{kind='vehicle'}
function addCommandHandler(n,callback) assert(n=='gsafinalepractice');handler=callback end
function isElement(e) return e==alice or e==bob or e==car end
function getElementType(e) return e.kind end
function outputChatBox(line,owner) assert(#line<256);chat[#chat+1]={line,owner} end
function getPlayerAccount() error('summary must not read an account') end
function setAccountData() error('summary must not change an account') end
function getElementPosition() error('summary must not use an actual map position') end
dofile(root..'/server/finale_practice.lua')
local names={old_center='Old Center',port='Port',waterfront='Waterfront',serra='Serra'}
local r=target.metric_rows
for _,player in ipairs({alice,bob}) do
    chat={}
    handler(player,'gsafinalepractice','summary')
    assert(#chat==4)
    for _,entry in ipairs(chat) do assert(entry[2]==player) end
    assert(chat[1][1]:find('not a citywide average',1,true))
    assert(chat[2][1]:find(string.format('%.0f%% coverage (%s, failed)',r[1][4]*100,names[r[1][2]]),1,true))
    assert(chat[2][1]:find(string.format('%.0f returns/m² (%s, earliest tie)',r[2][4],names[r[2][2]]),1,true))
    assert(chat[2][1]:find(string.format('%.3f m plane RMSE (%s, failed)',r[3][4],names[r[3][2]]),1,true))
    assert(chat[3][1]:find(string.format('%.0f%% coverage (%s)',r[4][4]*100,names[r[4][2]]),1,true))
    assert(chat[3][1]:find(string.format('%.2f%% cross-slope RMSE (%s)',r[5][4]*100,names[r[5][2]]),1,true))
    assert(r[6][3]=='insufficient_data' and r[6][4]==J.null)
    assert(chat[3][1]:find('insufficient data ('..names[r[6][2]]..'), not zero',1,true))
    assert(chat[4][1]:find('No Office submission or payout',1,true))
end
chat={}
handler(alice,'gsafinalepractice','summary','extra')
assert(#chat==1 and chat[1][2]==alice and chat[1][1]:find('Use /gsafinalepractice summary.',1,true))
handler(car,'gsafinalepractice','summary')
assert(#chat==1)
print('GSA_MTA_FINALE_OFFICE_ROLLUP_PRACTICE_PASS 6')
