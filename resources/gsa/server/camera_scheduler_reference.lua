-- Private prepared lesson; no photo, autonomy, storage, or mission operation.
local A=GSA.originalCameraSchedulerReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsacameraqueue',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsacameraqueue [en|pt]') end
    local t=assert(A.sequence({initial_sequence=0,steps={
        {operation='capture',tick=0,auto_drain=false},
        {operation='capture',tick=30,auto_drain=false},
        {operation='drain',max_to_drain=1},
        {operation='capture',tick=60,auto_drain=true}}}))
    if lang=='pt' then
        tell(player,'Câmera inicial original: 2 Hz / 60 ticks por segundo; uma amostra pendente em 0,5 s.')
        tell(player,('Tick 0: sequência %d, fila %d. Tick 30: saturada, %d descartada; próxima sequência ainda %d.'):format(t[1].capture_sequence,t[1].pending,t[2].saturated_dropped,t[2].next_sequence))
        tell(player,('Drenar %d libera espaço, sem recriar a foto perdida. Tick 60: sequência %d, fila %d após drenar.'):format(t[3].drained,t[4].capture_sequence,t[4].pending))
        tell(player,'Traço preparado; não aciona câmera, armazenamento, autonomia, missão ou progresso.')
    else
        tell(player,'Original initial camera: 2 Hz / 60 ticks per second; one pending sample in 0.5 s.')
        tell(player,('Tick 0: sequence %d, queue %d. Tick 30: saturated, %d dropped; next sequence still %d.'):format(t[1].capture_sequence,t[1].pending,t[2].saturated_dropped,t[2].next_sequence))
        tell(player,('Drain %d frees space, not the missed photo. Tick 60: sequence %d, queue %d after drain.'):format(t[3].drained,t[4].capture_sequence,t[4].pending))
        tell(player,'Prepared trace; no camera, storage, autonomy, mission or progress operation.')
    end
end)
