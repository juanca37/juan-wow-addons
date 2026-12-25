-- Calculadora de Compra
-- Al mirar en la subasta un material que conviertes en otra cosa (paño mágico en
-- vendas), dice cuánto ganas según hasta qué precio compres.
-- En una lista de resultados dice cuáles de esos materiales merece la pena abrir.
-- Solo lee la lista que ya tienes delante: no busca ni compra nada.
--
-- Qué se fabrica con cada material se elige en las opciones de Juan's Addons.

local JA = JuansAddons

local INTENTOS = 10
local MAX_LINEAS = 10
local ANCHO = 360
local TANDAS = { 1, 10, 20, 50, 100 } -- cuántos fabricar cuando se pierde dinero
local COLUMNAS = { 75, 60, 85, 115 }
local VERDE, NARANJA, GRIS = "|cff40ff40", "|cffff8040", "|cffb0b0b0"

local panel
local ultimo = "ninguno" -- último aviso de la subasta, para /compra
local encontrados = {} -- [material] = precio más bajo en la lista de resultados
local pulsado -- { material, cantidad } de la última vez que diste a comprar
local actual -- { material, lotes = { { precio, cantidad } }, completa, cantidad }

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

-- Lo que no se vende suelto también viene con el precio de una unidad.
local function LeerLotes(itemKey)
    local lotes = {}
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) do
        local fila = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if fila and (fila.buyoutAmount or 0) > 0 and fila.quantity > 0
            and not fila.containsOwnerItem and not fila.containsAccountItem then
            lotes[#lotes + 1] = { precio = fila.buyoutAmount, cantidad = fila.quantity }
        end
    end
    return lotes, C_AuctionHouse.HasFullItemSearchResults(itemKey)
end

-- ----------------------------------------------------------------------------
-- LA CUENTA
-- ----------------------------------------------------------------------------

-- Lo que sacas por cada objeto fabricado: al vendedor y en subasta sin comisión.
-- nil si el juego aún no lo ha cargado.
local function Ventas(resultado)
    local vendedor = select(11, C_Item.GetItemInfo(resultado))
    if not vendedor then return nil end
    return vendedor, JA.PrecioSubasta(nil, resultado) * (1 - JA.COMISION)
end

-- Lo que ganas comprando `unidades` que cuestan `coste` en total.
local function Ganancia(unidades, coste, venta, conversion)
    return math.floor(unidades / conversion.gasta) * conversion.saca * venta - coste
end

-- Un escalón por cada precio que deja dinero: si compras hasta ese precio, cuántos
-- te llevas, qué ganas con el más caro y qué ganas en total.
local function Escalones(lotes, venta, conversion)
    local porMaterial = venta * conversion.saca / conversion.gasta
    local lista, unidades, coste = {}, 0, 0
    for i, lote in ipairs(lotes) do
        if lote.precio >= porMaterial then break end
        unidades, coste = unidades + lote.cantidad, coste + lote.precio * lote.cantidad
        local siguiente = lotes[i + 1]
        if not siguiente or siguiente.precio ~= lote.precio then
            lista[#lista + 1] = { precio = lote.precio, unidades = unidades, cadaUno = porMaterial - lote.precio,
                total = Ganancia(unidades, coste, venta, conversion) }
        end
    end
    return lista
end

-- Con muchos precios se enseñan unos cuantos repartidos, siempre con el más barato
-- y el más caro.
local function Resumir(lista)
    if #lista <= MAX_LINEAS then return lista end
    local corta = {}
    for i = 0, MAX_LINEAS - 1 do
        corta[#corta + 1] = lista[1 + math.floor(i * (#lista - 1) / (MAX_LINEAS - 1) + 0.5)]
    end
    return corta
end

-- ----------------------------------------------------------------------------
-- LO QUE VAS A COMPRAR
-- ----------------------------------------------------------------------------

-- Cuántas unidades tienes puestas en la ventana de compra, la del juego o la de
-- Auctionator. nil si no se sabe.
local function CantidadElegida()
    local juego = AuctionHouseFrame and AuctionHouseFrame.CommoditiesBuyFrame
    if juego and juego:IsVisible() and juego.BuyDisplay then
        if juego.BuyDisplay:GetItemID() ~= actual.material then return nil end
        return juego.BuyDisplay:GetQuantitySelected()
    end
    local otra = AuctionatorBuyCommodityFrame
    if otra and otra:IsVisible() then
        if type(otra.selectedQuantity) == "number" then return otra.selectedQuantity end
        local caja = otra.DetailsContainer and otra.DetailsContainer.Quantity
        if caja and caja.GetNumber then return caja:GetNumber() end
    end
    return pulsado and pulsado.material == actual.material and pulsado.cantidad or nil
end

-- Unidades, coste y precio más alto al comprar `cantidad`, de más barato a más caro.
local function Compra(lotes, cantidad)
    local unidades, coste, alto = 0, 0, 0
    for _, lote in ipairs(lotes) do
        local n = math.min(cantidad - unidades, lote.cantidad)
        if n <= 0 then break end
        unidades, coste, alto = unidades + n, coste + n * lote.precio, lote.precio
    end
    return unidades, coste, alto
end

-- Cuando no se gana nada, lo que cuesta fabricar unos cuantos para subir la
-- profesión: una fila por tanda, hasta donde haya material a la venta.
local function Perdidas(lotes, venta, conversion)
    local hay = 0
    for _, lote in ipairs(lotes) do hay = hay + lote.cantidad end
    local filas = {}
    for _, veces in ipairs(TANDAS) do
        local cantidad = veces * conversion.gasta
        if cantidad > hay then break end
        local _, coste, alto = Compra(lotes, cantidad)
        local total = Ganancia(cantidad, coste, venta, conversion)
        filas[#filas + 1] = { veces = veces, alto = alto, cadaUno = total / veces, total = total }
    end
    return filas
end

-- ----------------------------------------------------------------------------
-- PANEL
-- ----------------------------------------------------------------------------

-- "+40c" en verde o "-10c" en naranja.
local function ConSigno(cobre)
    if cobre >= 0 then return VERDE .. "+" .. JA.Dinero(cobre) .. "|r" end
    return NARANJA .. "-" .. JA.Dinero(-cobre) .. "|r"
end

-- `columnas` es una lista de filas de cuatro textos, o nil.
local function Ajustar(titulo, texto, columnas, pie)
    panel.titulo:SetText(titulo)
    panel.texto:SetText(texto)
    for i, columna in ipairs(panel.columnas) do
        local lineas = {}
        for j, fila in ipairs(columnas or {}) do lineas[j] = fila[i] end
        columna:SetText(table.concat(lineas, "\n"))
    end
    panel.pie:SetText(pie or "")
    local tabla = columnas and panel.columnas[1]:GetStringHeight() or 0
    panel.pie:ClearAllPoints()
    panel.pie:SetPoint("TOPLEFT", panel.texto, "BOTTOMLEFT", 0, -20 - tabla)
    local boton = panel.historial and 26 or 0
    panel:SetHeight(panel.titulo:GetStringHeight() + panel.texto:GetStringHeight() + tabla
        + (pie and panel.pie:GetStringHeight() or 0) + 60 + boton)
    panel:Show()
end

-- La lista de resultados: el más barato de cada material y lo que ganas con él.
local function PintarResultados()
    local filas, falta = {}, false
    for material, precio in pairs(encontrados) do
        local conversion = JA.Conversion(material)
        local vendedor, subasta
        if conversion then vendedor, subasta = Ventas(conversion.resultado) end
        if vendedor then
            local ganas = math.max(vendedor, subasta) * conversion.saca / conversion.gasta - precio
            filas[#filas + 1] = { material = material, precio = precio, ganas = ganas }
        elseif conversion then
            C_Item.RequestLoadItemDataByID(conversion.resultado)
            falta = true
        end
    end
    if #filas == 0 then
        panel:Hide()
        return falta
    end
    table.sort(filas, function(a, b)
        if a.ganas ~= b.ganas then return a.ganas > b.ganas end
        return a.material < b.material
    end)
    local partes = {}
    for i = 1, math.min(#filas, MAX_LINEAS) do
        local f = filas[i]
        partes[i] = ("%s\n%s con el más barato (%s)"):format(C_Item.GetItemNameByID(f.material) or "?",
            ConSigno(f.ganas), JA.Dinero(f.precio))
    end
    Ajustar("Materiales para fabricar", table.concat(partes, "\n\n"), nil,
        GRIS .. "Abre uno para ver cuánto ganas con cada precio.|r")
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
    local titulo = ("%s > %s"):format(C_Item.GetItemNameByID(actual.material) or "?",
        C_Item.GetItemNameByID(conversion.resultado) or "?")
    local lotes = actual.lotes
    if #lotes == 0 then
        Ajustar(titulo, "No hay ninguno a la venta.")
        return
    end

    -- El vendedor paga seguro. Solo si con él no ganas nada se cuenta la subasta.
    local venta, donde = vendedor, "al vendedor"
    local escalones = Escalones(lotes, venta, conversion)
    if #escalones == 0 and subasta > vendedor then
        venta, donde = subasta, "en subasta, si se vende"
        escalones = Escalones(lotes, venta, conversion)
    end
    local texto = ("Cada uno: %s %s"):format(JA.Dinero(venta), donde)

    actual.cantidad = CantidadElegida()
    local unidades, coste, alto = Compra(lotes, actual.cantidad or 0)
    if unidades > 1 then
        texto = texto .. ("\n\nSi compras %d, hasta %s:\nTe cuestan %s\nCon el más caro: %s\nEn total: %s"):format(
            unidades, JA.Dinero(alto), JA.Dinero(coste),
            ConSigno(venta * conversion.saca / conversion.gasta - alto),
            ConSigno(Ganancia(unidades, coste, venta, conversion)))
    end

    local pie = {}
    local historial = JA.Historial
    if historial then
        local precio, cuantos, t = historial.UltimaCompra(actual.material)
        if precio then
            pie[1] = ("Tu última compra: %d a %s (%s)"):format(cuantos, JA.Dinero(precio), historial.NombreDia(t):lower())
        end
    end
    local columnas
    if #escalones == 0 then
        texto = texto .. ("\n\n%sNo compensa comprar.|r Si es para subir la profesión, perderías:"):format(NARANJA)
        columnas = { { GRIS .. "Fabricas|r", GRIS .. "Hasta|r", GRIS .. "Cada vez|r", GRIS .. "En total|r" } }
        for _, p in ipairs(Perdidas(lotes, venta, conversion)) do
            columnas[#columnas + 1] = { tostring(p.veces), JA.Dinero(p.alto), ConSigno(p.cadaUno), ConSigno(p.total) }
        end
    else
        columnas = { { GRIS .. "Hasta|r", GRIS .. "Compras|r", GRIS .. "El más caro|r", GRIS .. "En total|r" } }
        for _, e in ipairs(Resumir(escalones)) do
            columnas[#columnas + 1] = { JA.Dinero(e.precio), tostring(e.unidades), ConSigno(e.cadaUno), ConSigno(e.total) }
        end
        -- El juego entrega la lista por partes: puede haber más que dejen dinero.
        if not actual.completa and escalones[#escalones].precio == lotes[#lotes].precio then
            pie[#pie + 1] = "Puede haber más: baja en la lista para cargarlos."
        end
    end
    if venta == vendedor and subasta > vendedor then
        pie[#pie + 1] = ("En subasta sacarías %s por cada uno, si se vende."):format(JA.Dinero(subasta))
    end
    Ajustar(titulo, texto, columnas, #pie > 0 and GRIS .. table.concat(pie, "\n") .. "|r" or nil)
end

local function CrearTexto(fuente, ancho)
    local texto = panel:CreateFontString(nil, "ARTWORK", fuente)
    texto:SetWidth(ancho)
    texto:SetJustifyH("LEFT")
    texto:SetSpacing(3)
    return texto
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
    panel:SetWidth(ANCHO)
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
    -- La cantidad cambia al pulsar un precio o escribirla: se mira unas veces por segundo.
    local espera = 0
    panel:SetScript("OnUpdate", function(_, pasado)
        espera = espera + pasado
        if espera < 0.2 then return end
        espera = 0
        if actual and CantidadElegida() ~= actual.cantidad then Pintar() end
    end)

    local cerrar = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    cerrar:SetPoint("TOPRIGHT", 0, 0)

    panel.titulo = CrearTexto("GameFontNormal", ANCHO - 50)
    panel.titulo:SetPoint("TOPLEFT", 12, -12)
    panel.texto = CrearTexto("GameFontHighlight", ANCHO - 24)
    panel.texto:SetPoint("TOPLEFT", panel.titulo, "BOTTOMLEFT", 0, -10)
    panel.columnas = {}
    local x = 0
    for i, ancho in ipairs(COLUMNAS) do
        panel.columnas[i] = CrearTexto("GameFontHighlightSmall", ancho)
        panel.columnas[i]:SetPoint("TOPLEFT", panel.texto, "BOTTOMLEFT", x, -12)
        x = x + ancho
    end
    panel.pie = CrearTexto("GameFontHighlightSmall", ANCHO - 24)
    if JA.Historial then
        panel.historial = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        panel.historial:SetSize(90, 22)
        panel.historial:SetPoint("BOTTOMRIGHT", -10, 10)
        panel.historial:SetText("Historial")
        panel.historial:SetScript("OnClick", function() JA.Historial.Abrir(actual and actual.material) end)
    end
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

local function Mostrar(material, lotes, completa)
    table.sort(lotes, function(a, b) return a.precio < b.precio end)
    local esta = { material = material, lotes = lotes, completa = completa }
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
        actual, pulsado = nil, nil
        wipe(encontrados)
        if panel then panel:Hide() end
        return
    end
    if evento == "COMMODITY_PURCHASE_SUCCEEDED" then
        pulsado = nil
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
        Mostrar(objeto, lotes, completa)
    elseif objeto and objeto.itemID then
        local lotes, completa = LeerLotes(objeto)
        Mostrar(objeto.itemID, lotes, completa)
    end
end)

JA.AlCambiarConversiones(function()
    if panel and panel:IsShown() then Pintar() end
end)

-- Al dar a comprar se sabe la cantidad aunque la ventana sea de otro addon.
hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function(material, cantidad)
    pulsado = { material = material, cantidad = cantidad }
end)
eventos:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED")

-- Para saber qué falla si el panel no sale.
SLASH_CALCULADORACOMPRA1 = "/compra"
SlashCmdList["CALCULADORACOMPRA"] = function()
    JA.Mensaje(("calculadora: último aviso %s, objeto %s, lotes %d, cantidad %s, fabricas %s, panel %s"):format(ultimo,
        tostring(actual and actual.material), actual and #actual.lotes or 0, tostring(actual and actual.cantidad),
        tostring(actual and JA.Elegida(actual.material)), panel and (panel:IsVisible() and "visible" or "oculto") or "sin crear"))
end
