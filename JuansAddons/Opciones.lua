-- Pantalla de opciones: qué fabricas con cada material.
-- Se abre con /juan o desde Opciones > Accesorios > Juan's Addons.

local JA = JuansAddons

local ALTO = 30
local filas = {}
local categoria

local panel = CreateFrame("Frame")
panel:Hide()

local titulo = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
titulo:SetPoint("TOPLEFT", 16, -16)
titulo:SetText("Qué fabricas con cada material")

local ayuda = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
ayuda:SetPoint("TOPLEFT", titulo, "BOTTOMLEFT", 0, -8)
ayuda:SetPoint("RIGHT", panel, "RIGHT", -32, 0)
ayuda:SetJustifyH("LEFT")
ayuda:SetText("El valor de la bolsa cuenta cada material como lo que haces con él. Pulsa el botón para cambiarlo. "
    .. "Abre la ventana de una profesión para que aparezcan aquí tus recetas de un solo material.")

local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", ayuda, "BOTTOMLEFT", 0, -12)
scroll:SetPoint("BOTTOMRIGHT", -32, 12)
local lista = CreateFrame("Frame", nil, scroll)
lista:SetSize(600, 1)
scroll:SetScrollChild(lista)

local function Nombre(itemID)
    local nombre = C_Item.GetItemNameByID(itemID)
    if not nombre then C_Item.RequestLoadItemDataByID(itemID) end
    return nombre or "..."
end

-- Pasa a la siguiente opción; después de la última, "Vender en bruto".
local function Siguiente(material)
    local resultados = {}
    for resultado in pairs(JA.OpcionesDe(material)) do resultados[#resultados + 1] = resultado end
    table.sort(resultados)
    local actual = JA.Elegida(material)
    if not actual then return resultados[1] end
    for i, resultado in ipairs(resultados) do
        if resultado == actual then return resultados[i + 1] end
    end
end

local Pintar

local function CrearFila(i)
    local fila = CreateFrame("Frame", nil, lista)
    fila:SetSize(600, ALTO)
    fila:SetPoint("TOPLEFT", 0, -(i - 1) * ALTO)
    fila.icono = fila:CreateTexture(nil, "ARTWORK")
    fila.icono:SetSize(22, 22)
    fila.icono:SetPoint("LEFT")
    fila.nombre = fila:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fila.nombre:SetPoint("LEFT", fila.icono, "RIGHT", 8, 0)
    fila.nombre:SetSize(160, ALTO)
    fila.nombre:SetJustifyH("LEFT")
    fila.boton = CreateFrame("Button", nil, fila, "UIPanelButtonTemplate")
    fila.boton:SetSize(220, 22)
    fila.boton:SetPoint("LEFT", fila.nombre, "RIGHT", 4, 0)
    fila.boton:SetScript("OnClick", function()
        JA.Elegir(fila.material, Siguiente(fila.material))
        Pintar()
    end)
    fila.valor = fila:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    fila.valor:SetPoint("LEFT", fila.boton, "RIGHT", 8, 0)
    return fila
end

-- "3p 10c > 4p", en verde si fabricar gana y en naranja si pierde.
local function Comparacion(material, conversion)
    local bruto = JA.ValorUnidad(material)
    if not bruto then return "" end
    if not conversion then return JA.Dinero(bruto) end
    local unidad = JA.ValorUnidad(conversion.resultado)
    if not unidad then return "" end
    local fabricado = unidad * conversion.saca / conversion.gasta
    return ("%s > %s%s|r"):format(JA.Dinero(bruto), fabricado >= bruto and "|cff40ff40" or "|cffff8040", JA.Dinero(fabricado))
end

function Pintar()
    local materiales = JA.Materiales()
    table.sort(materiales, function(a, b)
        local x, y = Nombre(a), Nombre(b)
        if x ~= y then return x < y end
        return a < b
    end)
    for i, material in ipairs(materiales) do
        local fila = filas[i] or CrearFila(i)
        filas[i] = fila
        fila.material = material
        local conversion = JA.Conversion(material)
        fila.icono:SetTexture(C_Item.GetItemIconByID(material))
        fila.nombre:SetText(Nombre(material))
        if conversion then
            fila.boton:SetText(("%s (%d por %d)"):format(Nombre(conversion.resultado), conversion.saca, conversion.gasta))
        else
            fila.boton:SetText("Vender en bruto")
        end
        fila.valor:SetText(Comparacion(material, conversion))
        fila:Show()
    end
    for i = #materiales + 1, #filas do filas[i]:Hide() end
    lista:SetHeight(math.max(#materiales * ALTO, 1))
end

-- Los nombres llegan poco a poco la primera vez: se repinta una vez por tanda.
local pendiente = false
panel:SetScript("OnShow", function()
    panel:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    Pintar()
end)
panel:SetScript("OnHide", function() panel:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end)
panel:SetScript("OnEvent", function()
    if pendiente then return end
    pendiente = true
    C_Timer.After(0.3, function()
        pendiente = false
        if panel:IsVisible() then Pintar() end
    end)
end)

categoria = Settings.RegisterCanvasLayoutCategory(panel, "Juan's Addons")
Settings.RegisterAddOnCategory(categoria)

function JA.AbrirOpciones()
    if InCombatLockdown() then
        JA.Mensaje("las opciones no se pueden abrir en combate.")
        return
    end
    Settings.OpenToCategory(categoria:GetID())
end

SLASH_JUANSADDONS1 = "/juan"
SlashCmdList["JUANSADDONS"] = JA.AbrirOpciones
