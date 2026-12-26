-- Bilingual private reading of a fresh prepared coordinator, not live protection.
local P=GSA.originalCalmPolicy
local function tell(player,line) outputChatBox('[GSA Geopédia] '..line,player) end
addCommandHandler('gsacalmpolicy',function(player,_,lang,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    if extra or (lang and lang~='en' and lang~='pt') then
        tell(player,'Usage: /gsacalmpolicy [en|pt]');return
    end
    local s=P.new()
    assert(s.apply('queue',{event_id='prepared_a'}))
    local queued=assert(s.apply('queue',{event_id='prepared_z'})).pending_count
    assert(s.apply('register_dog',{dog_id='prepared_dog_1',distance_m=18}))
    assert(s.apply('step_dog',{dog_id='prepared_dog_1',dt_s=2.5,distance_m=25}))
    local enabled=assert(s.apply('set_city',{enabled=true}))
    assert(s.apply('set_contract',{enabled=true,reserved_area_id='prepared_area'}))
    local held=assert(s.apply('set_city',{enabled=false}))
    local off=assert(s.apply('set_contract',{enabled=false}))
    local released=assert(s.apply('resolve',{}))
    if lang=='pt' then
        tell(player,('Exemplo: %d avisos pendentes antes da proteção; %d depois de ligar Cidade calma.'):format(queued,enabled.pending_count))
        tell(player,('O cão para após %.1f s; o tempo registrado não é zerado.'):format(enabled.dogs[1].elapsed_s):gsub('%.',',',1))
        tell(player,held.protection_active and 'Desligar Cidade calma não encerra a proteção de um contrato calmo.' or 'Proteção desligada.')
        tell(player,('Depois de desligar os dois modos, %d avisos antigos retornam. Nenhuma permissão ou aprovação é concedida.'):format(#released.result))
    else
        tell(player,('Example: %d pending cues before protection; %d after enabling Calm City.'):format(queued,enabled.pending_count))
        tell(player,('The dog stops after %.1f s; the recorded time is not reset.'):format(enabled.dogs[1].elapsed_s))
        tell(player,held.protection_active and 'Turning off Calm City does not end an active calm contract’s protection.' or 'Protection off.')
        tell(player,('After turning both modes off, %d old cues return. This grants no survey permission or approval.'):format(#released.result))
    end
    assert(not off.protection_active)
end)
