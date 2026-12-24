-- Mejor Valor Bolsa
-- Suma, montón a montón, lo que más te da: el vendedor o la subasta con la
-- comisión ya restada (precios de Auctionator). Los ligados y los grises van a
-- precio de vendedor. Solo lee: no vende, no mueve y no borra nada.

local NOMBRE = "MejorValorBolsa"
local COMISION = 0.05 -- comisión de la casa de subastas sobre el precio de venta
local GRIS = 0
local ULTIMA_BOLSA = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4
local VENTANAS = { "ContainerFrameCombinedBags", "ContainerFrame1" }
local OTRAS_BOLSAS = { "Baganator", "Bagnon", "BetterBags", "AdiBags", "ArkInventory", "VoidBags" }

local botones = {}     -- [ventana] = botón con la cifra
local valor = 0
local faltanDatos = false
local pendiente = false
local eventos = CreateFrame("Frame")
local Actualizar

-- ----------------------------------------------------------------------------
-- CÁLCULO
-- ----------------------------------------------------------------------------

local function API()
    return Auctionator and Auctionator.API and Auctionator.API.v1
end

-- Precio por unidad en Auctionator, o 0 si no lo tiene.
local function PrecioSubasta(link, itemID)
    local api = API()
    if not api then return 0 end
    local ok, precio
    if link and not (issecretvalue and issecretvalue(link)) then
        ok, precio = pcall(api.GetAuctionPriceByItemLink, NOMBRE, link)
    else
        ok, precio = pcall(api.GetAuctionPriceByItemID, NOMBRE, itemID)
    end
    return ok and type(precio) == "number" and precio or 0
end

-- Lo que más te dan por un montón, o nil si el juego aún no ha cargado el objeto.
local function ValorMonton(info)
    local cantidad = info.stackCount or 1
    local vendedor = select(11, C_Item.GetItemInfo(info.itemID))
    if not vendedor then
        C_Item.RequestLoadItemDataByID(info.itemID)
        return nil
    end
    local mejor = vendedor * cantidad
    if not info.isBound and info.quality ~= GRIS then
        local bruto = PrecioSubasta(info.hyperlink, info.itemID) * cantidad
        mejor = math.max(mejor, bruto - math.ceil(bruto * COMISION))
    end
    return mejor
end

local function Calcular()
    local total = 0
    faltanDatos = false
    for bolsa = 0, ULTIMA_BOLSA do
        for hueco = 1, C_Container.GetContainerNumSlots(bolsa) do
            local info = C_Container.GetContainerItemInfo(bolsa, hueco)
            if info then
                local mejor = ValorMonton(info)
                if mejor then total = total + mejor else faltanDatos = true end
            end
        end
    end
    return math.floor(total)
end

-- ----------------------------------------------------------------------------
-- AVENTURA: un clic en la cifra la empieza, otro la termina
-- MejorValorBolsaAventura = { inicio = bolsas + oro al empezar, segundos = tiempo jugado }
-- ----------------------------------------------------------------------------

local reloj -- GetTime() desde el que falta por sumar tiempo

local function Aventura()
    local a = MejorValorBolsaAventura
    return type(a) == "table" and a.inicio and a or nil
end

local function SumarTiempo()
    local a = Aventura()
    if a and reloj then
        a.segundos = a.segundos + GetTime() - reloj
        reloj = GetTime()
    end
end

local function Ganado()
    return valor + GetMoney() - Aventura().inicio
end

local function ConSigno(cobre, formato)
    local color = cobre < 0 and "|cffff6060-" or "|cff40ff40+"
    return color .. "|r" .. formato(math.abs(cobre))
end

local function Entero(cobre)
    return GetMoneyString(math.floor(cobre), true)
end

local function Duracion(segundos)
    local minutos = math.floor(segundos / 60)
    if minutos < 60 then return minutos .. " min" end
    return ("%d h %d min"):format(math.floor(minutos / 60), minutos % 60)
end

-- Con menos de 5 minutos el oro por hora no dice nada.
local function PorHora()
    local segundos = Aventura().segundos
    return segundos >= 300 and Ganado() * 3600 / segundos or nil
end

local function AlternarAventura()
    Actualizar()
    if faltanDatos then
        print("Mejor Valor Bolsa: el juego aún está cargando tus objetos, prueba en unos segundos.")
        return
    end
    if Aventura() then
        SumarTiempo()
        local ganado, hora = Ganado(), PorHora()
        print(("Aventura terminada: %s en %s%s."):format(ConSigno(ganado, Entero),
            Duracion(Aventura().segundos), hora and " (" .. ConSigno(hora, Entero) .. " por hora)" or ""))
        MejorValorBolsaAventura = {}
    else
        MejorValorBolsaAventura = { inicio = valor + GetMoney(), segundos = 0 }
        reloj = GetTime()
        print("¡Empieza la aventura! Haz clic otra vez en la cifra cuando termines.")
    end
    Actualizar()
end

-- ----------------------------------------------------------------------------
-- TUS SUBASTAS
-- El juego solo las enseña con la subasta abierta: se guarda lo último visto.
-- MejorValorBolsaSubastas = { activas, vendidas (ya sin comisión), n, visto }
-- ----------------------------------------------------------------------------

local VENDIDA = (Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold) or 1
local COBRO_ESPERA = 5       -- segundos entre abrir la carta y que llegue el oro
local subastaAbierta = false
local consultaPendiente = false
local cobroHasta = 0
local oroAntes

local function Subastas()
    local s = MejorValorBolsaSubastas
    return type(s) == "table" and s.visto and s or nil
end

local function LeerSubastas()
    if not subastaAbierta then return end
    local activas, vendidas, n = 0, 0, 0
    for i = 1, C_AuctionHouse.GetNumOwnedAuctions() do
        local info = C_AuctionHouse.GetOwnedAuctionInfo(i)
        if info then
            -- Precio de la subasta entera, no por unidad.
            local bruto = info.buyoutAmount or info.bidAmount or 0
            local neto = bruto - math.ceil(bruto * COMISION)
            if info.status == VENDIDA then
                vendidas = vendidas + neto
            else
                activas, n = activas + neto, n + 1
            end
        end
    end
    MejorValorBolsaSubastas = { activas = activas, vendidas = vendidas, n = n, visto = GetServerTime() }
end

local function ConsultarSubastas(intentos)
    if not subastaAbierta then
        consultaPendiente = false
    elseif C_AuctionHouse.IsThrottledMessageSystemReady() then
        consultaPendiente = false
        C_AuctionHouse.QueryOwnedAuctions({})
    elseif intentos > 0 then
        C_Timer.After(1, function() ConsultarSubastas(intentos - 1) end)
    else
        consultaPendiente = false
    end
end

-- Varias publicaciones seguidas hacen una sola consulta.
local function PedirSubastas()
    if not consultaPendiente then
        consultaPendiente = true
        C_Timer.After(1.5, function() ConsultarSubastas(15) end)
    end
end

-- Al cobrar una venta en el buzón, ese oro deja de estar en la subasta.
local function NotarCarta(indice)
    if GetInboxInvoiceInfo(indice) == "seller" then
        cobroHasta = GetTime() + COBRO_ESPERA
    end
end

local function CambioDeOro()
    local oro = GetMoney()
    local s = Subastas()
    local entra = oro - (oroAntes or oro)
    oroAntes = oro
    if s and entra > 0 and GetTime() <= cobroHasta then
        local deVendidas = math.min(entra, s.vendidas)
        s.vendidas = s.vendidas - deVendidas
        s.activas = math.max(s.activas - (entra - deVendidas), 0)
    end
end

local function Hace(momento)
    local minutos = math.floor((GetServerTime() - momento) / 60)
    if minutos < 1 then return "ahora mismo" end
    if minutos < 60 then return "hace " .. minutos .. " min" end
    if minutos < 1440 then return "hace " .. math.floor(minutos / 60) .. " h" end
    return "hace " .. math.floor(minutos / 1440) .. " d"
end

-- ----------------------------------------------------------------------------
-- CIFRA EN LA BOLSA
-- ----------------------------------------------------------------------------

-- A partir de 1 de oro el cobre sobra.
local function Corto(cobre)
    if cobre >= 10000 then cobre = cobre - cobre % 100 end
    return GetMoneyString(cobre, true)
end

local function AlEntrar(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:AddLine("Lo que vale lo que llevas")
    GameTooltip:AddDoubleLine("Bolsas", Entero(valor), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine("Oro", Entero(GetMoney()), 1, 0.82, 0, 1, 1, 1)
    local s = Subastas()
    if s then
        GameTooltip:AddDoubleLine(("En subasta (%d)"):format(s.n), Entero(s.activas), 1, 0.82, 0, 1, 1, 1)
        if s.vendidas > 0 then
            GameTooltip:AddDoubleLine("Vendido, por cobrar", Entero(s.vendidas), 1, 0.82, 0, 1, 1, 1)
        end
        GameTooltip:AddDoubleLine("Total", Entero(valor + GetMoney() + s.activas + s.vendidas), 0.25, 1, 0.25, 0.25, 1, 0.25)
        GameTooltip:AddLine("Subastas vistas " .. Hace(s.visto), 0.7, 0.7, 0.7)
    else
        GameTooltip:AddDoubleLine("Total", Entero(valor + GetMoney()), 0.25, 1, 0.25, 0.25, 1, 0.25)
        GameTooltip:AddLine("Abre la subasta para contar lo que tienes puesto", 0.7, 0.7, 0.7)
    end
    if not API() then
        GameTooltip:AddLine("Sin Auctionator: solo precios de vendedor", 1, 0.4, 0.4)
    end
    GameTooltip:AddLine(" ")
    if Aventura() then
        SumarTiempo()
        local hora = PorHora()
        GameTooltip:AddLine("Aventura en curso")
        GameTooltip:AddDoubleLine("Ganado", ConSigno(Ganado(), Entero), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine("Tiempo", Duracion(Aventura().segundos), 1, 0.82, 0, 1, 1, 1)
        if hora then
            GameTooltip:AddDoubleLine("Por hora", ConSigno(hora, Entero), 1, 0.82, 0, 1, 1, 1)
        end
        GameTooltip:AddLine("Clic: terminar la aventura", 0.5, 0.8, 1)
    else
        GameTooltip:AddLine("Clic: empezar una aventura", 0.5, 0.8, 1)
    end
    GameTooltip:Show()
end

local function CrearBoton(nombre, padre)
    local boton = CreateFrame("Button", nombre, padre)
    boton:SetSize(80, 14)
    boton.texto = boton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    boton.texto:SetPoint("LEFT")
    boton:SetScript("OnEnter", AlEntrar)
    boton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    boton:SetScript("OnClick", function(self)
        AlternarAventura()
        AlEntrar(self)
    end)
    return boton
end

local function UsaOtrasBolsas()
    for _, nombre in ipairs(OTRAS_BOLSAS) do
        if C_AddOns.IsAddOnLoaded(nombre) then return true end
    end
    return false
end

local function BuscarBolsas()
    if not UsaOtrasBolsas() then
        for _, nombre in ipairs(VENTANAS) do
            local ventana = _G[nombre]
            local dinero = ventana and (_G[nombre .. "MoneyFrame"] or ventana.MoneyFrame)
            if dinero and not botones[ventana] then
                local boton = CrearBoton(nil, ventana)
                boton:SetPoint("LEFT", dinero, "LEFT", 8, 0)
                boton:SetFrameLevel(dinero:GetFrameLevel() + 1)
                botones[ventana] = boton
            end
        end
    end
    -- Sin las bolsas de Blizzard: cifra suelta que se mueve arrastrándola.
    if next(botones) == nil then
        local boton = CrearBoton("MejorValorBolsaSuelto", UIParent)
        boton:SetPoint("CENTER", UIParent, "CENTER", 0, -190)
        boton:SetMovable(true)
        boton:SetClampedToScreen(true)
        boton:RegisterForDrag("LeftButton")
        boton:SetScript("OnDragStart", boton.StartMoving)
        boton:SetScript("OnDragStop", boton.StopMovingOrSizing)
        botones[UIParent] = boton
    end
end

function Actualizar()
    pendiente = false
    valor = Calcular()
    local texto = "|cffffd100Vale:|r " .. Corto(valor)
    if Aventura() then
        texto = texto .. "  " .. ConSigno(Ganado(), Corto)
    end
    for _, boton in pairs(botones) do
        boton.texto:SetText(texto)
        boton:SetWidth(math.max(boton.texto:GetStringWidth(), 20))
    end
end

-- Varios avisos seguidos (saquear, vender) hacen un solo cálculo.
local function Pedir()
    if not pendiente then
        pendiente = true
        C_Timer.After(0.2, Actualizar)
    end
end

-- ----------------------------------------------------------------------------
-- ARRANQUE
-- ----------------------------------------------------------------------------

local function Iniciar()
    MejorValorBolsaAventura = MejorValorBolsaAventura or {}
    reloj = GetTime()
    BuscarBolsas()
    local api = API()
    if api and api.RegisterForDBUpdate then
        pcall(api.RegisterForDBUpdate, NOMBRE, Pedir) -- tras escanear la subasta
    end
    eventos:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventos:RegisterEvent("BAG_UPDATE_DELAYED")
    eventos:RegisterEvent("PLAYER_MONEY")
    eventos:RegisterEvent("PLAYER_LOGOUT")
    eventos:RegisterEvent("AUCTION_HOUSE_SHOW")
    eventos:RegisterEvent("AUCTION_HOUSE_CLOSED")
    eventos:RegisterEvent("AUCTION_HOUSE_AUCTION_CREATED")
    eventos:RegisterEvent("AUCTION_CANCELED")
    eventos:RegisterEvent("OWNED_AUCTIONS_UPDATED")
    oroAntes = GetMoney()
    for _, nombre in ipairs({ "TakeInboxMoney", "AutoLootMailItem" }) do
        if type(_G[nombre]) == "function" then hooksecurefunc(nombre, NotarCarta) end
    end
    eventos:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    Pedir()
end

eventos:RegisterEvent("PLAYER_LOGIN")
eventos:SetScript("OnEvent", function(_, evento)
    if evento == "PLAYER_LOGIN" then
        Iniciar()
    elseif evento == "PLAYER_LOGOUT" then
        SumarTiempo()
    elseif evento == "AUCTION_HOUSE_SHOW" then
        subastaAbierta = true
        PedirSubastas()
    elseif evento == "AUCTION_HOUSE_CLOSED" then
        subastaAbierta = false
    elseif evento == "AUCTION_HOUSE_AUCTION_CREATED" or evento == "AUCTION_CANCELED" then
        PedirSubastas()
    elseif evento == "OWNED_AUCTIONS_UPDATED" then
        LeerSubastas()
    elseif evento == "PLAYER_MONEY" then
        CambioDeOro()
        Pedir()
    elseif evento ~= "GET_ITEM_INFO_RECEIVED" or faltanDatos then
        Pedir()
    end
end)
