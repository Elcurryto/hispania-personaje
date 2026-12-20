-- Utilidades compartidas (cliente y servidor) sobre pieces.lua y people.lua
Catalog = {}

local function tagMatches(tag, gender)
    return tag == 'a' or (gender == 'male' and tag == 'm') or (gender == 'female' and tag == 'f')
end

-- ---------------------------------------------------------------- modelos

if Config.UseModels == false then
    Config.Models = {} -- sin selector de peds: solo piezas y cuerpo sobre el personaje online
elseif Config.UsePeopleCatalog and #Config.Models == 0 and type(HispaniaPeople) == 'table' then
    local seen = {}
    for _, p in ipairs(HispaniaPeople) do
        local gender = (p[1] == 'f') and 'female' or 'male'
        local k = gender .. ':' .. p[2]
        seen[k] = (seen[k] or 0) + 1
        local label = p[2]
        if seen[k] > 1 then label = ('%s %d'):format(p[2], seen[k]) end
        Config.Models[#Config.Models + 1] = {
            label = label, gender = gender, model = '0x' .. p[3],
        }
    end
end

-- ---------------------------------------------------------------- piezas

local cache = {}

-- Lista de hashes (texto hex) de una categoría para un género
function Catalog.list(slot, gender)
    local ck = slot .. ':' .. gender
    if cache[ck] then return cache[ck] end
    local out = {}
    local raw = type(HispaniaPieces) == 'table' and HispaniaPieces[slot]
    if type(raw) == 'string' then
        for hash, tag in raw:gmatch('(%x+):(%a)') do
            if tagMatches(tag, gender) then out[#out + 1] = hash end
        end
    end
    cache[ck] = out
    return out
end

-- Categorías de Config.Slots con cuántas piezas hay para cada género
function Catalog.slotInfo()
    local t = {}
    for _, s in ipairs(Config.Slots) do
        local m, f = #Catalog.list(s.key, 'male'), #Catalog.list(s.key, 'female')
        if m > 0 or f > 0 then
            t[#t + 1] = { key = s.key, label = s.label, group = s.group, view = s.view or 'full', male = m, female = f }
        end
    end
    return t
end

local MAX_ITEMS = 64

-- sel = { [categoria] = índice (1..n, dentro de la lista del género) }
-- Devuelve items (números), variants (ceros) y chosen (categoria -> hash texto).
function Catalog.resolve(sel, gender)
    local items, variants, chosen = {}, {}, {}
    if type(sel) ~= 'table' or (gender ~= 'male' and gender ~= 'female') then
        return items, variants, chosen
    end
    for _, s in ipairs(Config.Slots) do
        if #items >= MAX_ITEMS then break end
        local idx = tonumber(sel[s.key])
        if idx and idx >= 1 then
            local hash = Catalog.list(s.key, gender)[math.floor(idx)]
            local n = hash and tonumber(hash, 16)
            if n then
                items[#items + 1] = n
                variants[#variants + 1] = 0
                chosen[s.key] = hash
            end
        end
    end
    return items, variants, chosen
end

-- Reconstruye items/variants desde lo guardado (categoria -> hash texto)
function Catalog.fromChosen(chosen)
    local items, variants = {}, {}
    if type(chosen) ~= 'table' then return items, variants end
    for _, s in ipairs(Config.Slots) do
        if #items >= MAX_ITEMS then break end
        local n = type(chosen[s.key]) == 'string' and tonumber(chosen[s.key], 16)
        if n then
            items[#items + 1] = n
            variants[#variants + 1] = 0
        end
    end
    return items, variants
end
