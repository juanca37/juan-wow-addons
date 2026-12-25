-- Dónde Vender
-- Marca los iconos de la pestaña Venta de Auctionator:
--   moneda   renta más el vendedor que la subasta, quitada la comisión
--   martillo lo conviertes en otra cosa, así que no lo vendas en bruto
--   nada     renta la subasta, o no hay precio para comparar
-- Al pasar el ratón dice los dos precios.

local NOMBRE = ...
local JA = JuansAddons

local MONEDA = "Interface\\MoneyFrame\\UI-GoldIcon"
local MARTILLO = "Interface\\Icons\\Trade_BlackSmithing"

local botones = setmetatable({}, { __mode = "k" }) -- [botón] = { itemID, link, marca }

-- La marca de un objeto y la línea que lo explica. El tercer valor es true si el
-- juego aún no ha cargado el objeto.
local function Consejo(itemID, link)
    local conversion = JA.Conversion(itemID)
    if conversion then
        local nombre = C_Item.GetItemNameByID(conversion.resultado) or "otra cosa"
        return MARTILLO, "Lo conviertes en " .. nombre .. ": no lo vendas en bruto"
    end
    local vendedor = select(11, C_Item.GetItemInfo(itemID))
    if not vendedor then
        C_Item.RequestLoadItemDataByID(itemID)
        return nil, nil, true
    end
    local subasta = JA.PrecioSubasta(link, itemID) * (1 - JA.COMISION)
    if subasta <= 0 then return nil, "Sin precio de subasta para comparar" end
    if vendedor > subasta then
        return MONEDA, ("Mejor al vendedor: %s (subasta: %s)"):format(JA.Dinero(vendedor), JA.Dinero(subasta))
    end
    return nil, ("Mejor en subasta: %s (vendedor: %s)"):format(JA.Dinero(subasta), JA.Dinero(vendedor))
end

local repasar = false
local PintarTodos

local function Pintar(boton)
    local dato = botones[boton]
    local textura, falta, _
    if dato.itemID then textura, _, falta = Consejo(dato.itemID, dato.link) end
    if textura then
        dato.marca:SetTexture(textura)
        dato.marca:Show()
    else
        dato.marca:Hide()
    end
    if falta and not repasar and boton:IsVisible() then
        repasar = true
        C_Timer.After(1, PintarTodos)
    end
end

function PintarTodos()
    repasar = false
    for boton in pairs(botones) do Pintar(boton) end
end

local function AlEntrar(boton)
    local dato = botones[boton]
    if not dato.itemID or not GameTooltip:IsShown() then return end
    local _, texto = Consejo(dato.itemID, dato.link)
    if texto then
        GameTooltip:AddLine(texto, 1, 0.82, 0, true)
        GameTooltip:Show()
    end
end

-- Auctionator reutiliza los mismos botones para objetos distintos, así que el dato
-- se cambia siempre, también cuando el botón se queda vacío.
local function AlPonerObjeto(boton, info)
    local dato = botones[boton]
    if not dato then
        dato = { marca = boton:CreateTexture(nil, "OVERLAY", nil, 7) }
        dato.marca:SetSize(14, 14)
        dato.marca:SetPoint("TOPLEFT", 2, -2)
        botones[boton] = dato
        boton:HookScript("OnEnter", AlEntrar)
    end
    dato.link = type(info) == "table" and info.itemLink or nil
    dato.itemID = type(info) == "table" and info.itemID or nil
    if not dato.itemID and dato.link then dato.itemID = C_Item.GetItemInfoInstant(dato.link) end
    Pintar(boton)
end

local eventos = CreateFrame("Frame")
eventos:RegisterEvent("PLAYER_LOGIN")
eventos:SetScript("OnEvent", function()
    -- Los botones se crean al abrir la subasta: hay que engancharse antes.
    if not (AuctionatorGroupsViewItemMixin and AuctionatorGroupsViewItemMixin.SetItemInfo) then
        JA.Mensaje("Dónde Vender no reconoce esta versión de Auctionator y no marcará nada.")
        return
    end
    hooksecurefunc(AuctionatorGroupsViewItemMixin, "SetItemInfo", AlPonerObjeto)
    JA.AlCambiarConversiones(PintarTodos)
    local api = JA.Auctionator()
    if api and api.RegisterForDBUpdate then pcall(api.RegisterForDBUpdate, NOMBRE, PintarTodos) end
end)
