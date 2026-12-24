-- Private prepared lesson; no actual shutters or stereo reconstruction.
local A=GSA.originalAutoCameraStereoReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsaautostereo',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsaautostereo [en|pt]') end
    local function record(x)
        return {operation='record',position_enu={x,0,0},observed_target_ids={'target'},passed=true,lens_exceeded=false}
    end
    local function probe(x)
        return {operation='probe',position_enu={x,0,0},visible_target_ids={'target'},required_views_per_target=2}
    end
    local t=assert(A.sequence({steps={record(0),probe(1.66),probe(2.2),record(1.66),probe(6)}}))
    assert(not t[2].trigger and t[3].trigger and t[4].view_counts.target==2 and not t[5].trigger)
    if lang=='pt' then
        tell(player,'Estéreo automático original: duas vistas por alvo; segunda vista exige base horizontal de 2,2 m de cada vista anterior.')
        tell(player,'Uma vista registrada e válida exige espaçamento de aproximadamente 1,65 m. Não confunda com disparo automático.')
        tell(player,'Exemplo: 1,66 m não aciona a segunda foto automática, mas uma vista válida registrada ali conta como segunda.')
        tell(player,'Traço preparado: não aciona câmera, não triangula pontos, não altera regra angular ou missão.')
    else
        tell(player,'Original automatic stereo: two views per target; the next requires 2.2 m horizontal separation from every prior view.')
        tell(player,'Recording a valid view uses about 1.65 m spacing. That is not the automatic trigger threshold.')
        tell(player,'Example: 1.66 m does not auto-trigger the second photo, but a valid view already recorded there counts as the second.')
        tell(player,'Prepared trace: no shutter, triangulation, convergence or mission change.')
    end
end)
