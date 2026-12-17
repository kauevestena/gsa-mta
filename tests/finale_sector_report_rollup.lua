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
