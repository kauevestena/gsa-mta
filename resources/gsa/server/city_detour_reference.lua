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

-- Independent prepared event records. No scheduler, persistence, actual
-- road closures or sensor clutter are connected to this projector.
local kinds = {['trio-eletrico']=true, ['street-marathon']=true, ['pigeon-flock']=true}
local function finite(value)
    return type(value)=='number' and value==value and math.abs(value)<math.huge
end
local function lifecycle()
    local city, events, order = false, {}, {}
    local function snapshot()
        local active, closures, seen, rows = {}, {}, {}, {}
        for _, id in ipairs(order) do
            local e = events[id]
            rows[#rows+1] = {id, e.active, e.elapsed, e.duration, e.spectacle,
                e.threat, e.stress, e.clutter, e.reason or GSA.codec.null}
            if e.active then
                active[#active+1] = id
                for _, segment in ipairs(e.closed) do
                    if not seen[segment] then
                        seen[segment]=true
                        closures[#closures+1]=segment
                    end
                end
            end
        end
        table.sort(closures)
        return {city=city,active=active,closures=closures,records=rows}
    end
    local function apply(op, input)
        if type(input)~='table' or input==GSA.codec.null then return nil end
        local result=GSA.codec.null
        if op=='start' then
            if type(input.id)~='string' or not input.id:match('^[%w_-]+$') or events[input.id]
                or type(input.kind)~='string' or not kinds[input.kind]
                or type(input.closed)~='table' or input.closed==GSA.codec.null
                or not finite(input.duration_s) or input.duration_s<=0
                or type(input.calm_contract)~='boolean' then return nil end
            local closed={}
            for _, segment in ipairs(input.closed) do
                if type(segment)~='string' or not graph[segment] then return nil end
                closed[#closed+1]=segment
            end
            for index in pairs(input.closed) do
                if type(index)~='number' or index%1~=0 or index<1 or index>#closed then return nil end
            end
            local path=candidate('seg_entry','seg_loop_back',snapshot().closures,closed,input.duration_s)
            if not path then
                result='event.rejected.seals_unique_contract_route'
            else
                local calm=city or input.calm_contract
                events[input.id]={active=true, elapsed=0, duration=path.duration_s, spectacle=calm,
                    threat=not calm, stress=not calm, clutter=input.kind=='pigeon-flock' and .035 or 0,
                    closed=closed}
                order[#order+1]=input.id
                result='event.started'
            end
        elseif op=='set_city' then
            if type(input.enabled)~='boolean' then return nil end
            city=input.enabled
            if city then
                for _, e in pairs(events) do
                    if e.active then e.spectacle,e.threat,e.stress=true,false,false end
                end
            end
        elseif op=='step' then
            if not finite(input.dt_s) or input.dt_s<0 then return nil end
            for _, e in pairs(events) do
                if e.active then
                    if input.dt_s>=e.duration-e.elapsed then
                        e.active,e.elapsed,e.threat,e.stress=false,e.duration,false,false
                        e.reason='event.ended.duration_completed'
                    else
                        e.elapsed=e.elapsed+input.dt_s
                    end
                end
            end
        else return nil end
        local out=snapshot()
        out.result=result
        return out
    end
    return {apply=apply,snapshot=snapshot}
end

GSA.cityDetourReference = {candidate = candidate, after = after, protection = protection, lifecycle = lifecycle}

local languages = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}
local lines = {
    en = {
        banner = 'Prepared example. No live event, road closure, or survey change.',
        bypass = 'A Trio Elétrico closes the main lane, but both bypass segments stay open. A requested 180 s is capped at %d physical seconds.',
        blocked = 'The street marathon cannot close the only bridge. With no usable detour, it does not start.',
        overlap = 'The marathon ends at 90 s, but the Trio still closes the same lane. The lane reopens at 120 s, when both have ended.',
        lifecycle = 'Pigeon record: at %d s Calm City keeps elapsed time and the 0.035 clutter parameter, but switches threats off. Turning Calm City off does not rearm that event.',
        expiry = 'At %d s the record is inactive and its closure disappears. Stored clutter is a reference parameter, not a live error rate.',
        calm = 'In the prepared calm variant, spectacle stays and threats and hostile stress are off. The original scheduler does not start new events while Calm City is protecting the player.',
    },
    pt = {
        banner = 'Exercício simulado. Não inicia eventos, interdições nem mudanças no levantamento.',
        bypass = 'Um trio elétrico fecha a via principal, mas os dois trechos do desvio ficam abertos. A duração pedida de 180 s é limitada a %d segundos reais.',
        blocked = 'A maratona não pode fechar a única ponte. Sem desvio transitável, o evento não começa.',
        overlap = 'A maratona termina aos 90 s, mas o trio ainda fecha a mesma via. A via reabre aos 120 s, quando ambos terminam.',
        lifecycle = 'Registro de pombos: aos %d s, Cidade calma preserva o tempo e o parâmetro de 0,035, mas elimina ameaças. Desativá-la não reativa ameaças desse evento.',
        expiry = 'Aos %d s, o registro fica inativo e sua interdição termina. O parâmetro de dispersão não é uma taxa real de erro.',
        calm = 'Na variante calma do exercício, o espetáculo continua, sem ameaças nem estresse hostil. O sistema original não inicia eventos enquanto a Cidade calma protege o jogador.',
    },
}
local options = {bypass = true, blocked = true, overlap = true, calm = true, lifecycle = true}
addCommandHandler('gsadetour', function(player, _, scenario, language, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local function tell(text) outputChatBox('[GSA Reference] ' .. text, player) end
    local lang = language and languages[language:lower()] or (not language and 'en')
    local choice = scenario and scenario:lower() or 'bypass'
    if extra or not lang or not options[choice] then
        tell('/gsadetour [bypass|blocked|overlap|calm|lifecycle] [en|pt]')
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
    elseif choice == 'lifecycle' then
        local ex=lifecycle()
        assert(ex.apply('start',{id='pigeons',kind='pigeon-flock',closed={'seg_main'},duration_s=180,calm_contract=false}))
        assert(ex.apply('step',{dt_s=21}))
        assert(ex.apply('set_city',{enabled=true}))
        local disabled=assert(ex.apply('set_city',{enabled=false}))
        local record=disabled.records[1]
        assert(record[2] and record[5] and not record[6] and not record[7] and record[8]==.035)
        tell(text.lifecycle:format(record[3]))
        local ended=assert(ex.apply('step',{dt_s=99}))
        assert(not ended.records[1][2] and #ended.closures==0)
        tell(text.expiry:format(ended.records[1][3]))
    else
        local example = protection(false, true, 0)
        assert(example.spectacle_only and not example.threat and not example.hostile_stress)
        tell(text.calm)
    end
end)
