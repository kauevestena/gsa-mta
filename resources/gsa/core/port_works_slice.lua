-- Reconstruct calibrated worksite returns from the worksite range
-- observation and the capture-time mount. Does not imply protected custody.
GSA = GSA or {}
local Slice = {}
GSA.port_works_slice = Slice
local Polar, Ranges = GSA.tunnel_slice, GSA.port_works_range

function Slice.reconstruct(s)
    assert(Polar.valid_calibrated_header(s), 'invalid calibrated Ghost Construction slice')
    assert(Polar.valid_mount(s.mount), 'invalid captured LiDAR mount')
    assert(Polar.valid_return_array(s.returns, 1, 1024), 'invalid worksite return count')
    local pose = Ranges.solve(s.worksite_ranges, s.time_s)
    return {tick=s.tick, rack_calibrated=true, ranges_corridor=s.worksite_ranges.corridor,
        samples=Polar.project_returns(s,pose)}
end
