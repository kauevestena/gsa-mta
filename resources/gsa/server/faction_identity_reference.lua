-- Original fictional visual identity. Shared gsa-spec f5846e2845a5277d8fefc5d5a30c8db74f73bc8b.
-- Explicit player request only; no territory, encounter, permission or reward.
local catalog = {
    marco_torto = { en = "Crooked Benchmark Syndicate", pt = "Sindicato do Marco Torto",
        code = "sindicato_marco_torto", primary = "#B85D19", secondary = "#F4D35E",
        emblem = "emblem.marco_torto.bent_pin", clues = {"clue.marco_torto.fresh_mortar", "clue.marco_torto.shifted_brass_cap"},
        regions = {"old_center", "waterfront", "serra"} },
    cimento = { en = "Cement Cartel", pt = "Cartel do Cimento",
        code = "cartel_do_cimento", primary = "#4A5759", secondary = "#EDAFB8",
        emblem = "emblem.cimento.mixer_cone", clues = {"clue.cimento.wet_curb_stamp", "clue.cimento.unlisted_mixer_cone"},
        regions = {"port", "hills", "serra"} },
    mapa_velho = { en = "Old Map Mob", pt = "Máfia do Mapa Velho",
        code = "mafia_do_mapa_velho", primary = "#5E503F", secondary = "#EAE0D5",
        emblem = "emblem.mapa_velho.sepia_scroll", clues = {"clue.mapa_velho.1974_blueprint_scrap", "clue.mapa_velho.padlocked_sauna_barrier"},
        regions = {"old_center", "port", "serra"} },
    terra_plana = { en = "Flat Earth Society", pt = "Sociedade da Terra Plana",
        code = "sociedade_terra_plana", primary = "#2B2D42", secondary = "#8D99AE",
        emblem = "emblem.terra_plana.flat_disc", clues = {"clue.terra_plana.leaflet_on_lens", "clue.terra_plana.portable_beacon_hum"},
        regions = {"waterfront", "hills", "serra"} },
    mapafacil = { en = "EasyMap Inc.", pt = "MapaFácil S/A",
        code = "mapafacil_sa", primary = "#1D3557", secondary = "#A8DADC",
        emblem = "emblem.mapafacil.fast_pin", clues = {"clue.mapafacil.corporate_tire_strip", "clue.mapafacil.underbid_memo"},
        regions = {"old_center", "port", "waterfront", "serra"} },
}
local locales = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}
local function tell(player, line)
    outputChatBox('[GSA Geopédia] ' .. line, player)
end

addCommandHandler('gsafactionidentity', function(player, _, id, locale, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local lang = locale and locales[locale:lower()] or 'en'
    local faction = id and catalog[id:lower()]
    if extra or not faction or (locale and not locales[locale:lower()]) then
        tell(player, 'Usage: /gsafactionidentity marco_torto|cimento|mapa_velho|terra_plana|mapafacil [en|pt]')
        return
    end
    tell(player, faction[lang] .. ' / ' .. faction.code)
    tell(player, ('%s: %s / %s'):format(lang == 'pt' and 'Paleta original' or 'Original palette',
        faction.primary, faction.secondary))
    -- Only fixed catalog data enters the color-coded message. Numeric hex
    -- values remain visible separately even if a swatch is hard to see.
    outputChatBox(faction.primary .. ' [1] ' .. faction.secondary .. ' [2]', player, 231, 217, 176, true)
    tell(player, (lang == 'pt' and 'Símbolo fictício: ' or 'Fictional emblem: ') .. faction.emblem)
    tell(player, (lang == 'pt' and 'Regiões (IDs originais): ' or 'Regions (original IDs): ') .. table.concat(faction.regions, ', '))
    tell(player, (lang == 'pt' and 'Pistas (IDs originais): ' or 'Clues (original IDs): ') .. table.concat(faction.clues, ', '))
    tell(player, lang == 'pt' and 'Apenas referência. Não ativa encontros, territórios, autorização ou recompensa.'
        or 'Reference only. No encounter, territory, permission or reward is activated.')
end)
