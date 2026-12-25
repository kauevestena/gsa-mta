-- A private read-only Office view of the current trusted assignment.
-- No acceptance, acquisition, upload, recipe mutation, privacy or payment.
local pending={}
local function account(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and a or nil
end
local words={
    en={usage='Use /gsabusoffice [all|prune-rejected] [en|pt].',
        missing='No active verified Bus Corridor assignment.',
        empty='Upload protected reference photos before Office review.',
        busy='Office preview is already running.',
        fail='Protected Office preview unavailable; no data or approval changed.',
        report='Reference Office %s: %d selected faces; %d/%d eligible faces pass capture quality (%.1f%%).',
        limit='Reference records only. This is not native camera evidence, privacy approval or delivery.'},
    pt={usage='Use /gsabusoffice [all|prune-rejected] [en|pt].',
        missing='Nenhuma missão ativa de corredor verificada.',
        empty='Envie fotos de referência protegidas antes da revisão no escritório.',
        busy='A prévia do escritório já está em execução.',
        fail='Prévia protegida indisponível; nenhum dado ou aprovação foi alterado.',
        report='Escritório de referência %s: %d faces selecionadas; %d/%d elegíveis passam na qualidade (%.1f%%).',
        limit='Somente registros de referência. Não valida captura nativa, privacidade nem entrega.'}
}
addCommandHandler('gsabusoffice',function(player,_,recipe,language,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local t=words[language or 'en']
    local function tell(s) outputChatBox('[GSA Bus] '..s,player,180,230,255) end
    recipe=recipe or 'all'
    if not t or extra~=nil or (recipe~='all' and recipe~='prune-rejected') then tell(words.en.usage);return end
    if pending[player] then tell(t.busy);return end
    local owner=account(player)
    local career=owner and getAccountName(owner)
    local handle=owner and GSA.bus_calendar_session.handle(player)
    local state=handle and handle.current_assignment(player,owner)
    if not state or state.expired or state.contract~='HIST-05' then tell(t.missing);return end
    local assignment_id,revision=state.id,state.revision
    local protection=GSA.bus_campaign_protection.bind(player,assignment_id,handle.current_assignment)
    local ledger=protection and protection.inspect()
    if not ledger then tell(t.fail);return end
    if #ledger.batches==0 then tell(t.empty);return end
    local token={}
    pending[player]=token
    local function same()
        if pending[player]~=token or account(player)~=owner or getAccountName(owner)~=career
            or GSA.bus_calendar_session.handle(player)~=handle then return false end
        local current=handle.current_assignment(player,owner)
        return current and current.id==assignment_id and current.revision==revision and not current.expired
    end
    local function finish(db,result,why)
        local live=same()
        if pending[player]==token then pending[player]=nil end
        if db and isElement(db) then destroyElement(db) end
        if not live then return end
        if not result then tell(why=='upload_first' and t.empty or t.fail);return end
        local s=result.scope
        tell(string.format(t.report,recipe,#s.full_selected_sweep_ids,s.valid_face_count,
            #s.fraction_face_ids,100*s.valid_image_fraction))
        tell(t.limit)
    end
    GSA.bus_photo_store.open(function(ok,bind,db)
        if not ok or not same() then finish(db,nil);return end
        local store=bind(career)
        if not store then finish(db,nil);return end
        protection.office_review(store,recipe=='prune-rejected',function(result,why)
            finish(db,result,why)
        end)
    end)
end)
addEventHandler('onPlayerQuit',root,function() pending[source]=nil end)
addEventHandler('onPlayerLogout',root,function() pending[source]=nil end)
