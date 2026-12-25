-- Conversiones: qué fabricas con cada material.
-- El paño mágico que vas a convertir en vendas vale lo que valen las vendas.
-- Las recetas de un solo material se aprenden solas al abrir la ventana de la
-- profesión; en las opciones se elige cuál se usa, o ninguna.
--
-- JuansAddonsDB = {
--   recetas  = { [material] = { [resultado] = { gasta = 2, saca = 1 } } },
--   elegidas = { [material] = resultado, o false para venderlo en bruto },
-- }

local JA = JuansAddons

-- Vienen de serie: { resultado, gasta, saca, activada }.
local DE_SERIE = {
    [2770] = { { 2840, 1, 1, true } },                        -- mineral de cobre
    [2771] = { { 3576, 1, 1, true } },                        -- mineral de estaño
    [2775] = { { 2842, 1, 1, true } },                        -- mineral de plata
    [2772] = { { 3575, 1, 1, true } },                        -- mineral de hierro
    [2776] = { { 3577, 1, 1, true } },                        -- mineral de oro
    [3858] = { { 3860, 1, 1, true } },                        -- mineral de mitril
    [7911] = { { 6037, 1, 1, true } },                        -- mineral de veraplata
    [10620] = { { 12359, 1, 1, true } },                      -- mineral de torio
    [4338] = { { 8544, 1, 1, true }, { 8545, 2, 1, false } }, -- paño mágico
}

local avisar = {}

local function DB()
    JuansAddonsDB = JuansAddonsDB or {}
    JuansAddonsDB.recetas = JuansAddonsDB.recetas or {}
    JuansAddonsDB.elegidas = JuansAddonsDB.elegidas or {}
    return JuansAddonsDB
end

-- Todo lo que se puede hacer con un material: { [resultado] = { gasta, saca } }.
function JA.OpcionesDe(material)
    local opciones = {}
    for _, r in ipairs(DE_SERIE[material] or {}) do
        opciones[r[1]] = { gasta = r[2], saca = r[3] }
    end
    -- Lo leído del juego manda sobre lo que viene de serie.
    for resultado, receta in pairs(DB().recetas[material] or {}) do
        opciones[resultado] = receta
    end
    return opciones
end

function JA.Materiales()
    local vistos, lista = {}, {}
    for _, origen in ipairs({ DE_SERIE, DB().recetas }) do
        for material in pairs(origen) do
            if not vistos[material] then
                vistos[material] = true
                lista[#lista + 1] = material
            end
        end
    end
    return lista
end

-- El resultado elegido para un material, o nil si se vende en bruto.
function JA.Elegida(material)
    local elegida = DB().elegidas[material]
    if elegida == nil then
        for _, r in ipairs(DE_SERIE[material] or {}) do
            if r[4] then return r[1] end
        end
    end
    return elegida or nil
end

function JA.Elegir(material, resultado)
    DB().elegidas[material] = resultado or false
    for _, funcion in ipairs(avisar) do funcion() end
end

function JA.AlCambiarConversiones(funcion)
    avisar[#avisar + 1] = funcion
end

-- { resultado, gasta, saca } o nil.
function JA.Conversion(material)
    local resultado = JA.Elegida(material)
    local receta = resultado and JA.OpcionesDe(material)[resultado]
    if not receta then return nil end
    return { resultado = resultado, gasta = receta.gasta, saca = receta.saca }
end

-- ----------------------------------------------------------------------------
-- APRENDER LAS RECETAS DE LA VENTANA DE PROFESIÓN
-- ----------------------------------------------------------------------------

-- Material, resultado, gasta y saca si la receta lleva un único material.
local function UnSoloMaterial(id)
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    if not info or not info.learned then return end
    local receta = C_TradeSkillUI.GetRecipeSchematic(id, false)
    if not receta or not receta.outputItemID then return end
    local material, gasta
    for _, hueco in ipairs(receta.reagentSlotSchematics) do
        if hueco.required then
            local reactivo = hueco.reagents[1]
            if material or #hueco.reagents ~= 1 or not reactivo.itemID then return end
            material, gasta = reactivo.itemID, hueco.quantityRequired
        end
    end
    if material and gasta > 0 and material ~= receta.outputItemID then
        return material, receta.outputItemID, gasta, math.max(receta.quantityMin or 1, 1)
    end
end

local function EsDeOtro()
    for _, nombre in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
        local funcion = C_TradeSkillUI[nombre]
        if funcion and funcion() then return true end
    end
    return false
end

local function Aprender()
    if EsDeOtro() then return end
    local recetas = DB().recetas
    for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
        local ok, material, resultado, gasta, saca = pcall(UnSoloMaterial, id)
        if ok and material then
            recetas[material] = recetas[material] or {}
            recetas[material][resultado] = { gasta = gasta, saca = saca }
        end
    end
end

local pendiente = false
local eventos = CreateFrame("Frame")
eventos:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
eventos:SetScript("OnEvent", function()
    if pendiente then return end
    pendiente = true
    C_Timer.After(1, function()
        pendiente = false
        Aprender()
    end)
end)
