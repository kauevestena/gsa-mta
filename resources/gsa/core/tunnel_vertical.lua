-- HIST-06 vertical QC operates on already qualified, distinct returns in route order.
-- It does not select plate support, estimate poses, or evaluate the complete contract.
GSA = GSA or {}
local T = {}
GSA.tunnel_vertical = T

local absolute_limit_m, relative_limit_m, roundoff_m = 0.20, 0.10, 1e-12
local relative_min_returns = 5

local function array_size(values)
    assert(type(values) == 'table', 'expected a residual array')
    local count = 0
    for key in pairs(values) do
        assert(type(key) == 'number' and key >= 1 and key % 1 == 0, 'expected a dense array')
        count = count + 1
    end
    for index = 1, count do
        assert(values[index] ~= nil, 'expected a dense array')
    end
    return count
end

function T.evaluate(plate_residuals_m)
    assert(array_size(plate_residuals_m) == 3, 'expected three ordered check plates')
    local rmse, means = {}, {}
    local absolute_passed, enough_for_relative = true, true
    for i = 1, 3 do
        local values = plate_residuals_m[i]
        local n = array_size(values)
        local sum, squares = 0.0, 0.0
        for j = 1, n do
            local value = values[j]
            assert(type(value) == 'number' and math.abs(value) < math.huge, 'expected a finite residual')
            local residual = value + 0.0
            sum = sum + residual
            squares = squares + residual * residual
        end
        if n > 0 then
            rmse[i] = math.sqrt(squares / n)
            means[i] = sum / n
        end
        absolute_passed = absolute_passed and n > 0 and rmse[i] <= absolute_limit_m + roundoff_m
        enough_for_relative = enough_for_relative and n >= relative_min_returns
    end
    local relative_rmse_m
    if enough_for_relative then
        local first = means[2] - means[1]
        local second = means[3] - means[2]
        relative_rmse_m = math.sqrt((first * first + second * second) / 2)
    end
    return {
        plate_rmse_m = rmse, absolute_passed = absolute_passed,
        relative_rmse_m = relative_rmse_m,
        relative_passed = relative_rmse_m ~= nil and relative_rmse_m <= relative_limit_m + roundoff_m
    }
end
