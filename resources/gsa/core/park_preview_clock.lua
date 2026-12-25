-- Fixed-step bridge for a future private Park Sprint presentation. Render
-- frames and focus gaps do not become measurement samples.
local Park = GSA.park_sprint
local Clock = {}
GSA.park_preview_clock = Clock
local hz, ms_per_tick, max_frame_ms = 60, 1000 / 60, 100
local keys = {w=true,s=true,a=true,d=true,space=true}

function Clock.new()
    local actor, pending, inputs = Park.new_bicycle_preview(), 0, {}
    local preview = {}
    function preview.clear_input()
        inputs, pending = {}, 0
    end
    function preview.retry()
        actor = Park.new_bicycle_preview()
        preview.clear_input()
    end
    function preview.input(key, down)
        if not keys[key] or type(down) ~= 'boolean' then return false end
        inputs[key] = down
        return true
    end
    function preview.frame(dt_ms, focused)
        if focused ~= true or type(dt_ms) ~= 'number' or dt_ms ~= dt_ms or
                dt_ms < 0 or dt_ms > max_frame_ms then
            preview.clear_input()
            return 0
        end
        local report = actor.score()
        if report.state ~= 'ready' and report.state ~= 'riding' then return 0 end
        pending = pending + dt_ms
        local steps = math.floor((pending + 1e-9) / ms_per_tick)
        pending = math.max(0, pending - steps * ms_per_tick)
        for i = 1, steps do
            -- W/S and A/D are mutually cancelling; the brake has
            -- precedence in the original bicycle integrator.
            local throttle = (inputs.w and 1 or 0) - (inputs.s and 1 or 0)
            local steer = (inputs.a and 1 or 0) - (inputs.d and 1 or 0)
            actor.tick(1 / hz, throttle, inputs.space and 1 or 0, steer)
            report = actor.score()
            if report.state ~= 'ready' and report.state ~= 'riding' then return i end
        end
        return steps
    end
    preview.pose = function() return actor.pose() end
    preview.score = function() return actor.score() end
    preview.missed_gate = function() return actor.missed_gate() end
    preview.head = function() return actor.head() end
    preview.body_bank = function() return actor.body_bank() end
    return preview
end
