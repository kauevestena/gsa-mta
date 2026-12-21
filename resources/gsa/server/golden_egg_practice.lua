-- Original F18 optional activity. Only prepared examples, never player or world state.
-- gsa-spec f1d89063ac87d43783639799468c521594aba254, golden-egg-ledger 0.1.0.
local function egg_id(day, slot)
    return string.format('egg_day_%03d_slot_%02d', day, slot)
end

local function replay()
    local state, steps = {balance = 100, claimed = {}}, {}
    local function record(id, outcome)
        outcome.id, outcome.balance_coords = id, state.balance
        steps[#steps + 1] = outcome
    end
    local function list(id, day, blocked_slot)
        local active, blocked = {}, {}
        for slot = 0, 4 do
            local egg = egg_id(day, slot)
            if not state.claimed[egg] then
                active[#active + 1] = egg
                if slot == blocked_slot then blocked[#blocked + 1] = egg end
            end
        end
        record(id, {active_ids = active, blocked_ids = blocked})
    end
    local function collect(id, day, slot, blocked)
        local egg = egg_id(day, slot)
        local duplicate = not blocked and state.claimed[egg] == true
        local reward = (blocked or duplicate) and 0 or 10
        if reward > 0 then
            state.claimed[egg] = true
            state.balance = state.balance + reward
        end
        local reason = blocked and 'collectible.area_temporarily_blocked'
            or (duplicate and 'collectible.already_claimed' or nil)
        record(id, {egg_id = egg, succeeded = not blocked, already_claimed = duplicate,
            reason = reason, reward_coords = reward})
    end
    list('five-including-blocked', 3, 2)
    collect('blocked-not-consumed', 3, 2, true)
    list('open-same-identity', 3)
    collect('first-open-pickup', 3, 2, false)

    -- Restore a new simulated ledger and set of claims, not the player's save.
    local restored, ids = {balance = state.balance, claimed = {}}, {}
    for id in pairs(state.claimed) do
        restored.claimed[id] = true
        ids[#ids + 1] = id
    end
    table.sort(ids)
    state = restored
    record('restore-original-ledger-and-claims', {claimed_ids = ids})
    list('restore-removes-claimed-id', 3)
    collect('restored-duplicate-is-no-pay', 3, 2, false)
    list('next-campaign-day-new-ids', 4)
    collect('same-slot-next-day-pays-once', 4, 2, false)
    collect('next-day-repeat-is-no-pay', 4, 2, false)
    return steps
end

GSA.goldenEggPractice = {replay = replay}

local locales = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}
local help = '/gsaeggpractice <closure|reload|nextday> [en|pt]'
local copy = {
    en = {
        banner = 'Prepared practice only. No eggs placed, progress saved, or Coords awarded.',
        closure = 'Day 3 lists %d eggs, including blocked %s. Blocked: %d Coords. Reopened: %d Coords.',
        reload = 'After reload, %s is gone from the list (%d remain). A repeat would credit %d Coords.',
        nextday = 'Day 4 lists %d new IDs, including %s. First pickup: %d Coords. Repeat: %d Coords.',
    },
    pt = {
        banner = 'Exercício simulado. Não coloca ovos, salva progresso nem concede Coords.',
        closure = 'O dia 3 lista %d ovos, incluindo %s. A coleta renderia %d com bloqueio e %d Coords após reabrir.',
        reload = 'Ao recarregar, %s sai da lista (restam %d). Repetir a coleta renderia %d Coords.',
        nextday = 'O dia 4 lista %d novos IDs, incluindo %s. A primeira coleta renderia %d; repetir, %d Coords.',
    },
}

local function tell(player, message)
    outputChatBox('[GSA Reference] ' .. message, player)
end

addCommandHandler('gsaeggpractice', function(player, _, chapter, locale, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    chapter = chapter and chapter:lower()
    local lang = locale and locales[locale:lower()] or (not locale and 'en')
    if extra or not lang or (chapter ~= 'closure' and chapter ~= 'reload' and chapter ~= 'nextday') then
        tell(player, help)
        return
    end
    local text, r = copy[lang], replay()
    tell(player, text.banner)
    if chapter == 'closure' then
        tell(player, string.format(text.closure, #r[1].active_ids, r[1].blocked_ids[1], r[2].reward_coords, r[4].reward_coords))
    elseif chapter == 'reload' then
        tell(player, string.format(text.reload, r[5].claimed_ids[1], #r[6].active_ids, r[7].reward_coords))
    else
        tell(player, string.format(text.nextday, #r[8].active_ids, r[9].egg_id, r[9].reward_coords, r[10].reward_coords))
    end
end)
