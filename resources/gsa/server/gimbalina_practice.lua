-- Prepared examples only. Never reads campaign or inventory state.
local Recovery = GSA.gimbalinaRecovery

local function startle(kind) return {op = 'startle', kind = kind} end
local function tick(seconds, resting) return {op = 'tick', elapsed_s = seconds, resting = resting} end
local function corn() return {op = 'corn'} end
local scripts = {
    ordinary = {startle('horn'), startle('pothole'), startle('dog'), startle('fireworks'), corn(),
        corn(), tick(9.75, false), corn(), tick(0.25, false), corn(), tick(2, true)},
    retreat = {tick(4.75, false), tick(0.25, true), startle('horn'), tick(4.75, false), {op = 'restore'},
        tick(0.25, false), corn(), tick(10, true), startle('dog'), {op = 'office'}},
}

local function replay(name)
    local script = scripts[name]
    if not script then return nil end
    local state = {stress = name == 'ordinary' and 0 or 100, cooldown_s = 0, max_hold_s = 0,
        fled = false, retreat_count = 0, injured = false}
    local steps = {}
    for i, event in ipairs(script) do
        local fed
        if event.op == 'restore' then
            state = assert(Recovery.restore(state))
        else
            local problem
            state, problem, fed = Recovery.apply(state, event)
            assert(state, problem)
        end
        local row = assert(Recovery.restore(state))
        row.fed = fed
        steps[i] = row
    end
    return steps
end

GSA.gimbalinaPractice = {replay = replay}

local lang_for = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}
local help = '/gsagimbalina <corn|retreat|office|subtitle> [en|pt]'
local words = {
    en = {
        subtitle = 'Original script subtitle after corn (read-only):',
        cluck = 'Gimbalina: Steady cluck! Gimbalina stabilized the gimbal and settled optical jitter.',
        banner = 'Prepared practice only. No campaign, inventory or camera changes.',
        corn = 'Corn reduces stress from %d to %d. It is still blocked at %.2f s remaining; moving time counts. Two seconds at rest reduce %d to %d.',
        retreat = 'Rest resets the %.2f s hold to %.2f. Only a fresh %.0f consecutive seconds at maximum stress makes her leave safely.',
        office = 'Waiting or offering corn does not bring her back. The Office returns her unharmed at %d stress and preserves %d recorded retreat(s).',
    },
    pt = {
        subtitle = 'Legenda do roteiro original após o milho (somente leitura):',
        cluck = 'Gimbalina: Cocoricó estável! Gimbalina alinhou o cardã e zerou o tremor da câmera.',
        banner = 'Exercício simulado. Não altera campanha, inventário nem câmera.',
        corn = 'O milho baixa o estresse de %d para %d. Ainda faltam %.2f s para poder dar milho; o tempo em movimento conta. Dois segundos de repouso baixam de %d para %d.',
        retreat = 'O repouso zera a contagem de %.2f s (vai a %.2f). Ela só se afasta em segurança após %.0f segundos consecutivos de estresse máximo.',
        office = 'Esperar ou oferecer milho não a traz de volta. No Escritório ela volta ilesa, com estresse %d, e o histórico mantém %d afastamento(s).',
    },
}

local function tell(player, message)
    outputChatBox('[GSA Reference] ' .. message, player)
end

addCommandHandler('gsagimbalina', function(player, _, chapter, locale, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    chapter = chapter and chapter:lower()
    local lang = locale and lang_for[locale:lower()] or (not locale and 'en')
    if extra or not lang or (chapter ~= 'corn' and chapter ~= 'retreat' and chapter ~= 'office' and chapter ~= 'subtitle') then
        tell(player, help)
        return
    end
    local text = words[lang]
    if chapter == 'subtitle' then
        tell(player, text.subtitle)
        tell(player, text.cluck)
        return
    end
    local r = replay(chapter == 'corn' and 'ordinary' or 'retreat')
    tell(player, text.banner)
    if chapter == 'corn' then
        tell(player, text.corn:format(r[4].stress, r[5].stress, r[8].cooldown_s, r[10].stress, r[11].stress))
    elseif chapter == 'retreat' then
        tell(player, text.retreat:format(r[1].max_hold_s, r[2].max_hold_s, r[6].max_hold_s))
    else
        tell(player, text.office:format(r[10].stress, r[10].retreat_count))
    end
end)
