-- Calculadora de Compra
-- Al mirar en la subasta un material que conviertes en otra cosa (paño mágico en
-- vendas), dice cuántos compensa comprar, hasta qué precio y cuánto ganas.
-- En una lista de resultados dice cuáles de esos materiales merece la pena abrir.
-- Solo lee la lista que ya tienes delante: no busca ni compra nada.
--
-- Qué se fabrica con cada material se elige en las opciones de Juan's Addons.
-- CalculadoraCompraDB = { minimo = cobre que quieres ganar por objeto fabricado }

local JA = JuansAddons

local MINIMO = 20 -- cobre
local PASO = 5
local INTENTOS = 10
local MAX_LINEAS = 10
local VERDE, NARANJA, GRIS = "|cff40ff40", "|cffff8040", "|cffb0b0b0"

local panel
local ultimo = "ninguno" -- último aviso de la subasta, para /compra
local encontrados = {} -- [material] = precio más bajo en la lista de resultados
local actual -- { material, lotes = { { precio, cantidad } }, sueltos, completa }

local function Minimo()
    return CalculadoraCompraDB and CalculadoraCompraDB.minimo or MINIMO
end

-- ----------------------------------------------------------------------------
-- LEER LA LISTA
-- ----------------------------------------------------------------------------

-- Los materiales suelen venderse sueltos: eliges cuántos y te da los más baratos.
local function LeerSueltos(itemID)
    local lotes = {}
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) do
        local fila = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        local cantidad = fila and fila.quantity - (fila.numOwnerItems or 0) or 0
        if cantidad > 0 then lotes[#lotes + 1] = { precio = fila.unitPrice, cantidad = cantidad } end
    end
    return lotes, C_AuctionHouse.HasFullCommoditySearchResults(itemID)
end

-- Lo demás se vende por lotes cerrados, con un precio para el lote entero.
local function LeerLotes(itemKey)
    local lotes = {}
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) do
        local fila = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if fila and (fila.buyoutAmount or 0) > 0 and fila.quantity > 0
            and not fila.containsOwnerItem and not fila.containsAccountItem then
            lotes[#lotes + 1] = { precio = fila.buyoutAmount / fila.quantity, cantidad = fila.quantity }
        end
    end
    return lotes, C_AuctionHouse.HasFullItemSearchResults(itemKey)
end

-- ----------------------------------------------------------------------------
-- LA CUENTA
-- ----------------------------------------------------------------------------

-- Qué comprar si cada objeto fabricado se vende por `venta`. `lotes` va de más
-- barato a más caro. Sin `unidades` si no compensa nada.
local function Plan(venta, conversion, lotes, sueltos)
    local gasta, saca = conversion.gasta, conversion.saca
    local plan = { venta = venta, tope = (venta - Minimo()) * saca / gasta }
    local unidades, coste, comprados = 0, 0, 0
    for i, lote in ipairs(lotes) do
        if lote.precio > plan.tope then break end
        unidades, coste, comprados = unidades + lote.cantidad, coste + lote.precio * lote.cantidad, i
    end
    -- Los sueltos que no llegan para fabricar uno más se quitan de los más caros.
    local quitar = sueltos and unidades % gasta or 0
    for i = comprados, 1, -1 do
        local n = math.min(quitar, lotes[i].cantidad)
        unidades, coste, quitar = unidades - n, coste - n * lotes[i].precio, quitar - n
    end
    local ingresos = math.floor(unidades / gasta) * saca * venta
    if unidades > 0 and ingresos > coste then
        plan.unidades, plan.coste, plan.ganancia = unidades, coste, ingresos - coste
    end
    return plan
end

-- ----------------------------------------------------------------------------
-- PANEL
-- ----------------------------------------------------------------------------

local function Texto(plan, donde)
    return ("%s (%s cada uno)\nCompra %s%d|r, hasta %s la unidad\nTe cuestan %s\nGanas %s%s|r"):format(
        donde, JA.Dinero(plan.venta), VERDE, plan.unidades, JA.Dinero(plan.tope),
        JA.Dinero(plan.coste), VERDE, JA.Dinero(plan.ganancia))
end

-- Lo que sacas por cada objeto fabricado: al vendedor y en subasta sin comisión.
-- nil si el juego aún no lo ha cargado.
local function Ventas(resultado)
    local vendedor = select(11, C_Item.GetItemInfo(resultado))
    if not vendedor then return nil end
    return vendedor, JA.PrecioSubasta(nil, resultado) * (1 - JA.COMISION)
end

local function Ajustar(titulo, partes)
    panel.titulo:SetText(titulo)
    panel.texto:SetText(table.concat(partes, "\n\n"))
    panel.minimo:SetText("Ganar al menos " .. JA.Dinero(Minimo()) .. " por cada uno")
    panel:SetHeight(panel.titulo:GetStringHeight() + panel.texto:GetStringHeight() + 74)
    panel:Show()
end

-- La lista de resultados: el más barato de cada material y tu tope.
local function PintarResultados()
    local filas, falta = {}, false
    for material, precio in pairs(encontrados) do
        local conversion = JA.Conversion(material)
        local vendedor, subasta
        if conversion then vendedor, subasta = Ventas(conversion.resultado) end
        if vendedor then
            local tope = (math.max(vendedor, subasta) - Minimo()) * conversion.saca / conversion.gasta
            filas[#filas + 1] = { material = material, precio = precio, tope = math.max(tope, 0) }
        elseif conversion then
            C_Item.RequestLoadItemDataByID(conversion.resultado)
            falta = true
        end
    end
    if #filas == 0 then
        panel:Hide()
        return falta
    end
    -- Primero los que más dejan por unidad.
    table.sort(filas, function(a, b)
        local x, y = a.tope - a.precio, b.tope - b.precio
        if x ~= y then return x > y end
        return a.material < b.material
    end)
    local partes = {}
    for i = 1, math.min(#filas, MAX_LINEAS) do
        local f = filas[i]
        local compensa = f.precio <= f.tope
        partes[i] = ("%s\n%s%s|r desde %s, tu tope %s"):format(C_Item.GetItemNameByID(f.material) or "?",
            compensa and VERDE or NARANJA, compensa and "Compensa" or "No compensa", JA.Dinero(f.precio), JA.Dinero(f.tope))
    end
    partes[#partes + 1] = GRIS .. "Abre uno para ver cuántos comprar.|r"
    Ajustar("Materiales para fabricar", partes)
    return falta
end

local function Pintar()
    if not actual then
        if panel then PintarResultados() end
        return
    end
    local conversion = JA.Conversion(actual.material)
    if not conversion then
        if panel then panel:Hide() end
        return
    end
    local vendedor, subasta = Ventas(conversion.resultado)
    if not vendedor then
        panel:Hide()
        return
    end
    local seguro = Plan(vendedor, conversion, actual.lotes, actual.sueltos)
    local posible = subasta > vendedor and Plan(subasta, conversion, actual.lotes, actual.sueltos)

    local partes = {}
    if seguro.unidades then partes[#partes + 1] = Texto(seguro, "Al vendedor") end
    if posible and posible.unidades then
        partes[#partes + 1] = Texto(posible, "En subasta, si se venden")
    end
    local tope = math.max(seguro.tope, posible and posible.tope or 0)
    if #actual.lotes == 0 then
        partes[1] = "No hay ninguno a la venta."
    elseif #partes == 0 then
        partes[1] = ("%sNo compensa comprar.|r\nEl más barato: %s\nTu tope: %s"):format(
            NARANJA, JA.Dinero(actual.lotes[1].precio), JA.Dinero(math.max(tope, 0)))
    end
    -- El juego entrega la lista por partes: puede haber más por debajo del tope.
    if not actual.completa and #actual.lotes > 0 and actual.lotes[#actual.lotes].precio <= tope then
        partes[#partes + 1] = GRIS .. "Puede haber más: baja en la lista para cargarlos.|r"
    end

    Ajustar(("%s > %s"):format(C_Item.GetItemNameByID(actual.material) or "?",
        C_Item.GetItemNameByID(conversion.resultado) or "?"), partes)
end

local function BotonMinimo(signo, cambio)
    local boton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    boton:SetSize(22, 20)
    boton:SetText(signo)
    boton:SetScript("OnClick", function()
        CalculadoraCompraDB = CalculadoraCompraDB or {}
        CalculadoraCompraDB.minimo = math.max(0, Minimo() + cambio)
        Pintar()
    end)
    return boton
end

local function CrearPanel()
    panel = CreateFrame("Frame", nil, AuctionHouseFrame or UIParent, "BackdropTemplate")
    panel:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    panel:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
    panel:SetWidth(270)
    if AuctionHouseFrame then
        panel:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 6, -20)
    else
        panel:SetPoint("CENTER")
    end
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)

    local cerrar = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    cerrar:SetPoint("TOPRIGHT", 0, 0)

    panel.titulo = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    panel.titulo:SetPoint("TOPLEFT", 12, -12)
    panel.titulo:SetWidth(220)
    panel.titulo:SetJustifyH("LEFT")
    panel.texto = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    panel.texto:SetPoint("TOPLEFT", panel.titulo, "BOTTOMLEFT", 0, -10)
    panel.texto:SetWidth(246)
    panel.texto:SetJustifyH("LEFT")
    panel.texto:SetSpacing(3)

    local menos, mas = BotonMinimo("-", -PASO), BotonMinimo("+", PASO)
    menos:SetPoint("BOTTOMLEFT", 10, 10)
    mas:SetPoint("LEFT", menos, "RIGHT", 2, 0)
    panel.minimo = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    panel.minimo:SetPoint("LEFT", mas, "RIGHT", 6, 0)
end

-- El nombre y el precio de lo que fabricas pueden tardar en llegar.
local function PintarCuandoCargue(esta, resultado, intentos)
    if actual ~= esta then return end
    if C_Item.GetItemInfo(resultado) or intentos == 0 then
        Pintar()
        return
    end
    C_Item.RequestLoadItemDataByID(resultado)
    C_Timer.After(0.3, function() PintarCuandoCargue(esta, resultado, intentos - 1) end)
end

local function Mostrar(material, lotes, completa, sueltos)
    table.sort(lotes, function(a, b) return a.precio < b.precio end)
    local esta = { material = material, lotes = lotes, completa = completa, sueltos = sueltos }
    actual = esta
    local conversion = JA.Conversion(material)
    if not conversion then
        Pintar()
        return
    end
    if not panel then CrearPanel() end
    PintarCuandoCargue(esta, conversion.resultado, INTENTOS)
end

local repasar = false
local function MostrarResultados(intentos)
    actual = nil
    if not next(encontrados) then
        if panel then panel:Hide() end
        return
    end
    if not panel then CrearPanel() end
    if PintarResultados() and intentos > 0 and not repasar then
        repasar = true
        C_Timer.After(0.3, function()
            repasar = false
            if not actual and next(encontrados) then MostrarResultados(intentos - 1) end
        end)
    end
end

local function AnadirResultados(resultados)
    for _, fila in ipairs(resultados or {}) do
        local id = fila.itemKey.itemID
        if fila.minPrice > 0 and fila.totalQuantity > 0 and JA.Conversion(id) then
            encontrados[id] = math.min(encontrados[id] or math.huge, fila.minPrice)
        end
    end
    MostrarResultados(INTENTOS)
end

local eventos = CreateFrame("Frame")
eventos:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED")
eventos:RegisterEvent("COMMODITY_SEARCH_RESULTS_ADDED")
eventos:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED")
eventos:RegisterEvent("ITEM_SEARCH_RESULTS_ADDED")
eventos:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
eventos:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
eventos:RegisterEvent("AUCTION_HOUSE_CLOSED")
eventos:SetScript("OnEvent", function(_, evento, objeto)
    if evento == "AUCTION_HOUSE_CLOSED" then
        actual = nil
        wipe(encontrados)
        if panel then panel:Hide() end
        return
    end
    ultimo = evento
    if evento == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        wipe(encontrados)
        AnadirResultados(C_AuctionHouse.GetBrowseResults())
    elseif evento == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        AnadirResultados(objeto)
    elseif evento:find("^COMMODITY") then
        local lotes, completa = LeerSueltos(objeto)
        Mostrar(objeto, lotes, completa, true)
    elseif objeto and objeto.itemID then
        local lotes, completa = LeerLotes(objeto)
        Mostrar(objeto.itemID, lotes, completa, false)
    end
end)

JA.AlCambiarConversiones(function()
    if panel and panel:IsShown() then Pintar() end
end)

-- Para saber qué falla si el panel no sale.
SLASH_CALCULADORACOMPRA1 = "/compra"
SlashCmdList["CALCULADORACOMPRA"] = function()
    JA.Mensaje(("calculadora: último aviso %s, objeto %s, lotes %d, fabricas %s, panel %s"):format(ultimo,
        tostring(actual and actual.material), actual and #actual.lotes or 0,
        tostring(actual and JA.Elegida(actual.material)), panel and (panel:IsVisible() and "visible" or "oculto") or "sin crear"))
end
