-- Original F18 fleet reference. Does not read or write vehicle or career state.
local rows = {
    {id = "paint_geodetic_yellow", kind = "paint", title_key = "cosmetic.paint.geodetic_yellow", reference_price_coords = 0, visual_tag = "yellow"},
    {id = "paint_cobalt_fleet", kind = "paint", title_key = "cosmetic.paint.cobalt_fleet", reference_price_coords = 60, visual_tag = "cobalt"},
    {id = "paint_terracotta_stripe", kind = "paint", title_key = "cosmetic.paint.terracotta_stripe", reference_price_coords = 90, visual_tag = "terracotta"},
    {id = "sticker_compass_rose", kind = "sticker", title_key = "cosmetic.sticker.compass_rose", reference_price_coords = 0, visual_tag = "compass"},
    {id = "sticker_gnss_badge", kind = "sticker", title_key = "cosmetic.sticker.gnss_badge", reference_price_coords = 40, visual_tag = "gnss"},
    {id = "sticker_chicken_mascot", kind = "sticker", title_key = "cosmetic.sticker.chicken_mascot", reference_price_coords = 75, visual_tag = "gimbalina"},
    {id = "horn_standard", kind = "horn", title_key = "cosmetic.horn.standard", reference_price_coords = 0, visual_tag = "beep"},
    {id = "horn_cackle", kind = "horn", title_key = "cosmetic.horn.cackle", reference_price_coords = 45, visual_tag = "cackle"},
    {id = "horn_air_chime", kind = "horn", title_key = "cosmetic.horn.air_chime", reference_price_coords = 70, visual_tag = "chime"},
}
local names = {
    {"Geodetic yellow", "Amarelo geodésico"},
    {"Cobalt fleet", "Azul-cobalto da frota"},
    {"Terracotta stripe", "Faixa terracota"},
    {"Compass rose", "Rosa dos ventos"},
    {"GNSS badge", "Emblema GNSS"},
    {"Chicken mascot", "Mascote Gimbalina"},
    {"Standard", "Padrão"},
    {"Chicken cackle", "Cacarejo"},
    {"Air chime", "Buzina a ar"},
}
local defaults = {paint = 'paint_geodetic_yellow', sticker = 'sticker_compass_rose', horn = 'horn_standard'}
local categories = {'paint', 'sticker', 'horn'}
local locales = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}
local words = {
    en = {'Original fleet catalog. Reference prices only. Nothing to buy or equip here.',
        'Paints', 'Stickers', 'Horns', 'default'},
    pt = {'Catálogo original da frota. Preços de referência. Aqui não se compra nem se equipa nada.',
        'Pinturas', 'Adesivos', 'Buzinas', 'padrão'},
}
GSA.fleetCosmeticReference = {
    snapshot = function()
        local copy = {}
        for i, row in ipairs(rows) do
            local item = {}
            for key, value in pairs(row) do item[key] = value end
            copy[i] = item
        end
        return {entries = copy, defaults = {paint = defaults.paint, sticker = defaults.sticker, horn = defaults.horn}}
    end,
}
addCommandHandler('gsafleetlooks', function(player, _, locale, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local lang = locale and locales[locale:lower()] or (not locale and 'en')
    local function tell(line) outputChatBox('[GSA Reference] ' .. line, player) end
    if extra or not lang then
        tell('/gsafleetlooks [en|pt]')
        return
    end
    local text = words[lang]
    tell(text[1])
    for j, category in ipairs(categories) do
        local options = {}
        for i, row in ipairs(rows) do
            if row.kind == category then
                local label = names[i][lang == 'en' and 1 or 2]
                local suffix = row.id == defaults[category] and text[5]
                    or ('%d Coords'):format(row.reference_price_coords)
                options[#options + 1] = ('%s (%s)'):format(label, suffix)
            end
        end
        tell(text[j + 1] .. ': ' .. table.concat(options, ' | '))
    end
end)
