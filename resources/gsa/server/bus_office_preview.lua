-- Private Office views of the current trusted assignment. Format checking
-- uses temporary derivative staging, never a career or protected-source write.
-- No acceptance, acquisition, upload, recipe mutation, privacy approval or payment.
local pending={}
local stage_serial=0
local J=GSA.codec
local function account(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and a or nil
end
local words={
    en={usage='Use /gsabusoffice, /gsabusofficegeometry, /gsabusofficeprivacy or /gsabusofficeformat [all|prune-rejected] [en|pt].',
        missing='No active verified Bus Corridor assignment.',
        empty='Upload protected reference photos before Office review.',
        busy='Office preview is already running.',
        changed='Protected photos changed or became unavailable. Run the preview again.',
        fail='Protected Office preview unavailable; no data or approval changed.',
        report='Reference Office %s: %d selected faces; %d/%d eligible faces pass capture quality (%.1f%%).',
        geometry='Reference geometry: %d/%d stops have a qualifying two-view reconstruction.',
        solved='%s: %.1f degrees, %.3f m ray separation.',
        missing_pair='%s: no qualifying pair; recollect another view.',
        privacy='Reference privacy (Technical, no new confirmations): %d sensitive regions; %d already masked; %d distinct sample/target pairs pending.',
        privacy_limit='Preview only. No confirmation, protected pixels, or delivery changed.',
        format='Reference private format check: %d derived photos verified and the private stage discarded.',
        format_limit='Technical mode, no new confirmations. No product published or mission delivered.',
        format_pending='Format check blocked: privacy needs explicit confirmation or the selected record is invalid.',
        format_cleanup='Private format stage cleanup could not be verified. No product was published.',
        accuracy='Ray separation is not absolute accuracy; independent checkpoints are still required.',
        limit='Reference records only. This is not native camera evidence, privacy approval or delivery.'},
    pt={usage='Use /gsabusoffice, /gsabusofficegeometry, /gsabusofficeprivacy ou /gsabusofficeformat [all|prune-rejected] [en|pt].',
        missing='Nenhuma missão ativa de corredor verificada.',
        empty='Envie fotos de referência protegidas antes da revisão no escritório.',
        busy='A prévia do escritório já está em execução.',
        changed='As fotos protegidas mudaram ou ficaram indisponíveis. Execute a prévia novamente.',
        fail='Prévia protegida indisponível; nenhum dado ou aprovação foi alterado.',
        report='Escritório de referência %s: %d faces selecionadas; %d/%d elegíveis passam na qualidade (%.1f%%).',
        geometry='Geometria de referência: %d/%d paradas têm reconstrução válida com duas vistas.',
        solved='%s: %.1f graus, %.3f m de separação entre raios.',
        missing_pair='%s: sem par válido; recolete outra vista.',
        privacy='Privacidade de referência (modo Técnico, sem novas confirmações): regiões sensíveis: %d; já mascaradas: %d; pares amostra/alvo pendentes: %d.',
        privacy_limit='Somente prévia. Nenhuma confirmação, pixel protegido ou entrega foi alterada.',
        format='Formato privado de referência: fotos derivadas verificadas: %d; etapa privada descartada.',
        format_limit='Modo Técnico, sem novas confirmações. Nenhum produto publicado ou missão entregue.',
        format_pending='Verificação bloqueada: privacidade exige confirmação explícita ou registro selecionado inválido.',
        format_cleanup='Não foi possível verificar a limpeza da etapa privada. Nenhum produto publicado.',
        accuracy='A separação entre raios não é acurácia absoluta; ainda são necessários pontos de verificação independentes.',
        limit='Somente registros de referência. Não valida captura nativa, privacidade nem entrega.'}
}
local function preview(player,command,recipe,language,extra)
    local geometry=command=='gsabusofficegeometry'
    local privacy=command=='gsabusofficeprivacy'
    local format=command=='gsabusofficeformat'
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
    -- The assignment revision describes the assignment, not its photo
    -- custody. A new protected retake may leave that revision unchanged.
    -- Freeze the exact registered photo set from the invocation.
    local ledger_bytes=J.encode(ledger)
    local token={}
    pending[player]=token
    local function same_scope()
        if account(player)~=owner or getAccountName(owner)~=career
            or GSA.bus_calendar_session.handle(player)~=handle then return false end
        local current=handle.current_assignment(player,owner)
        return current and current.id==assignment_id and current.contract=='HIST-05'
            and current.revision==revision and not current.expired
    end
    local function same()
        if pending[player]~=token or not same_scope() then return false end
        local latest=protection.inspect()
        return latest~=nil and J.encode(latest)==ledger_bytes
            and pending[player]==token and same_scope()
    end
    local finished=false
    local staging_db
    local function finish(db,result,why)
        if finished then return end
        finished=true
        if staging_db and isElement(staging_db) then destroyElement(staging_db) end
        if db and isElement(db) then destroyElement(db) end
        local function clear() if pending[player]==token then pending[player]=nil end end
        local function stale()
            if pending[player]==token and same_scope() then tell(t.changed) end
            clear()
        end
        if not same() then stale();return end
        if not result then
            if format and why=='staged_derivative_cleanup_failed' then tell(t.format_cleanup)
            elseif format and why=='invalid_or_pending_derivative' then tell(t.format_pending)
            else tell(why=='upload_first' and t.empty or t.fail) end
            clear();return
        end
        if format then
            if type(result.count)~='number' or result.count<1 or result.count%1~=0 then tell(t.fail);clear();return end
            tell(string.format(t.format,result.count))
            if same() then tell(t.format_limit);clear() else stale() end
            return
        end
        if privacy then
            local p=result.privacy
            if type(p)~='table' or type(p.total_sensitive_regions)~='number'
                or type(p.applied_mask_count)~='number' or type(p.pending_unmasked_target_ids)~='table' then
                tell(t.fail);clear();return
            end
            tell(string.format(t.privacy,p.total_sensitive_regions,p.applied_mask_count,#p.pending_unmasked_target_ids))
            if same() then tell(t.privacy_limit);clear() else stale() end
            return
        end
        local s=geometry and result.scope or result
        tell(string.format(t.report,recipe,#s.full_selected_sweep_ids,s.valid_face_count,
            #s.fraction_face_ids,100*s.valid_image_fraction))
        if geometry and same() then
            local count=0
            for _,row in ipairs(result.geometry) do if row.sample_ids then count=count+1 end end
            tell(string.format(t.geometry,count,#result.geometry))
            for _,row in ipairs(result.geometry) do
                if not same() then stale();return end
                if row.sample_ids then
                    tell(string.format(t.solved,row.target_id,math.deg(row.convergence_rad),row.ray_separation_m))
                else tell(string.format(t.missing_pair,row.target_id)) end
            end
            if not same() then stale();return end
            tell(t.accuracy)
        end
        if same() then tell(t.limit);clear() else stale() end
    end
    GSA.bus_photo_store.open(function(ok,bind,db)
        if not ok or not same() then finish(db,nil);return end
        local store=bind(career)
        if not store then finish(db,nil);return end
        if format then
            -- Attempt-specific private stage; never reuse or expose an ID.
            -- Collision fails closed even across a resource restart.
            stage_serial=stage_serial+1
            local now=getRealTime()
            local digest=hash('sha256',J.encode({career,assignment_id,now.timestamp,getTickCount(),stage_serial}))
            if type(digest)~='string' or #digest~=64 or digest:find('[^0-9a-f]') then finish(db,nil);return end
            local id='preview-'..digest
            return GSA.bus_derived_stage_store.open(function(good,bind_stage,stage_db)
                staging_db=stage_db
                if not good or not same() then finish(db,nil);return end
                local staging=bind_stage(career,assignment_id)
                if not staging then finish(db,nil);return end
                protection.office_private_stage(store,recipe=='prune-rejected','Technical',false,function(fn)
                    if not same() then fn();return end
                    -- The controller owns cleanup; do not close the DB
                    -- before it handles a timer failure.
                    if not setTimer(fn,1,1) then error('private stage timer unavailable') end
                end,staging,id,function(result,why)
                    if not result then finish(db,nil,why);return end
                    local manifest=result.manifest
                    local count=type(manifest)=='table' and type(manifest.sample_records)=='table' and #manifest.sample_records or 0
                    local called=false
                    local function cleaned(ok)
                        if called then return end
                        called=true
                        if ok~=true then finish(db,nil,'staged_derivative_cleanup_failed')
                        elseif result.stage~=id or count==0 then finish(db,nil,'invalid_stage_receipt')
                        else finish(db,{count=count}) end
                    end
                    local ok=pcall(staging.discard,id,cleaned)
                    if not ok then cleaned(false) end
                end,same)
            end)
        end
        if privacy then
            -- Only a read-only Technical preview; no new mask confirmation.
            -- Never forward target IDs, raw pixels, hashes or derived bytes.
            return protection.office_privacy(store,recipe=='prune-rejected','Technical',false,function(fn)
                if not same() then fn();return end
                if not setTimer(fn,1,1) then finish(db,nil,'schedule_failed') end
            end,function(result,why)finish(db,result,why)end,same)
        end
        local review=geometry and protection.office_review or protection.office_fraction
        review(store,recipe=='prune-rejected',function(result,why)
            finish(db,result,why)
        end)
    end)
end
addCommandHandler('gsabusoffice',preview)
addCommandHandler('gsabusofficegeometry',preview)
addCommandHandler('gsabusofficeprivacy',preview)
addCommandHandler('gsabusofficeformat',preview)
addEventHandler('onPlayerQuit',root,function() pending[source]=nil end)
addEventHandler('onPlayerLogout',root,function() pending[source]=nil end)
