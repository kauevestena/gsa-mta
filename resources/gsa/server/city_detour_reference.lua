-- Prepared original F18 route examples. No live scheduler, roads, or saves.
local graph = {
    seg_entry = {'seg_main', 'seg_detour_in'},
    seg_main = {'seg_unique_bridge'},
    seg_detour_in = {'seg_detour_out'},
    seg_detour_out = {'seg_unique_bridge'},
    seg_unique_bridge = {'seg_loop_back'},
    seg_loop_back = {'seg_entry'},
}
local function candidate(entry, destination, current, proposed, seconds)
    local closed = {}
    for _, id in ipairs(current) do closed[id] = true end
    for _, id in ipairs(proposed) do closed[id] = true end
    if not graph[entry] or not graph[destination] or closed[entry] or closed[destination]
            or type(seconds) ~= 'number' or seconds ~= seconds or seconds == math.huge or seconds <= 0 then
        return nil
    end
    local queue, read, visited = {{entry}}, 1, {[entry] = true}
    while read <= #queue do
        local route = queue[read]
        read = read + 1
        local tail = route[#route]
        if tail == destination then
            return {route = route, warning_lead_s = 15, duration_s = math.min(seconds, 120)}
        end
        for _, next_id in ipairs(graph[tail]) do
            if not closed[next_id] and not visited[next_id] then
                local copy = {}
                for i, id in ipairs(route) do copy[i] = id end
                copy[#copy + 1] = next_id
                queue[#queue + 1] = copy
                visited[next_id] = true
            end
        end
    end
    return nil
end

local function after(events, elapsed)
    local active, closed, flags = {}, {}, {}
    for _, event in ipairs(events) do
        if elapsed < event.duration_s then
            active[#active + 1] = event.id
            for _, id in ipairs(event.closed) do
                if not flags[id] then
                    flags[id] = true
                    closed[#closed + 1] = id
                end
            end
        end
    end
    table.sort(closed)
    return {active = active, closures = closed}
end

local function protection(contract, city, elapsed)
    local calm = contract == true or city == true
    return {spectacle_only = calm, threat = not calm, hostile_stress = not calm, elapsed_s = elapsed}
end

GSA.cityDetourReference = {candidate = candidate, after = after, protection = protection}

local languages = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}
local lines = {
    en = {
        banner = 'Prepared example. No live event, road closure, or survey change.',
        bypass = 'A Trio Elétrico closes the main lane, but both bypass segments stay open. A requested 180 s is capped at %d physical seconds.',
        blocked = 'The street marathon cannot close the only bridge. With no usable detour, it does not start.',
        overlap = 'The marathon ends at 90 s, but the Trio still closes the same lane. The lane reopens at 120 s, when both have ended.',
        calm = 'In the prepared calm variant, spectacle stays and threats and hostile stress are off. The original scheduler does not start new events while Calm City is protecting the player.',
    },
    pt = {
        banner = 'Exercício simulado. Não inicia eventos, interdições nem mudanças no levantamento.',
        bypass = 'Um trio elétrico fecha a via principal, mas os dois trechos do desvio ficam abertos. A duração pedida de 180 s é limitada a %d segundos reais.',
        blocked = 'A maratona não pode fechar a única ponte. Sem desvio transitável, o evento não começa.',
        overlap = 'A maratona termina aos 90 s, mas o trio ainda fecha a mesma via. A via reabre aos 120 s, quando ambos terminam.',
        calm = 'Na variante calma do exercício, o espetáculo continua, sem ameaças nem estresse hostil. O sistema original não inicia eventos enquanto a Cidade calma protege o jogador.',
    },
}
local options = {bypass = true, blocked = true, overlap = true, calm = true}
addCommandHandler('gsadetour', function(player, _, scenario, language, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local function tell(text) outputChatBox('[GSA Reference] ' .. text, player) end
    local lang = language and languages[language:lower()] or (not language and 'en')
    local choice = scenario and scenario:lower() or 'bypass'
    if extra or not lang or not options[choice] then
        tell('/gsadetour [bypass|blocked|overlap|calm] [en|pt]')
        return
    end
    local text = lines[lang]
    tell(text.banner)
    if choice == 'bypass' then
        local example = assert(candidate('seg_entry', 'seg_loop_back', {}, {'seg_main'}, 180))
        tell(text.bypass:format(example.duration_s))
    elseif choice == 'blocked' then
        assert(not candidate('seg_entry', 'seg_loop_back', {}, {'seg_unique_bridge'}, 90))
        tell(text.blocked)
    elseif choice == 'overlap' then
        local both = {{id = 'trio', duration_s = 120, closed = {'seg_main'}},
            {id = 'marathon', duration_s = 90, closed = {'seg_main'}}}
        assert(#after(both, 90).closures == 1 and #after(both, 120).closures == 0)
        tell(text.overlap)
    else
        local example = protection(false, true, 0)
        assert(example.spectacle_only and not example.threat and not example.hostile_stress)
        tell(text.calm)
    end
end)
