-- Dónde Vender
-- Marca los iconos de la pestaña Venta de Auctionator con lo que más renta:
--   moneda     el vendedor
--   subastador la subasta
--   martillo   fabricar algo con ello y vender eso
--   ?          no hay precio de subasta para comparar
-- Con la subasta abierta, el tooltip de cualquier objeto dice los precios.

local NOMBRE = ...
local JA = JuansAddons

local MONEDA = "Interface\\MoneyFrame\\UI-GoldIcon"
local SUBASTA = "Interface\\Minimap\\Tracking\\Auctioneer"
local MARTILLO = "Interface\\Icons\\Trade_BlackSmithing"
local DUDA = "Interface\\Icons\\INV_Misc_QuestionMark"

-- La subasta tiene que dar al menos un 20 % más que el vendedor: por menos no
-- compensan el depósito, la espera y el riesgo de que no se venda.
local VENTAJA = 1.2

local botones = setmetatable({}, { __mode = "k" }) -- [botón] = { itemID, link, marca }

-- La marca de un objeto y la línea que la explica. Sin marca, el juego aún no ha
-- cargado los datos.
local function Consejo(itemID, link)
    local vendedor = select(11, C_Item.GetItemInfo(itemID))
    if not vendedor then
        C_Item.RequestLoadItemDataByID(itemID)
        return nil
    end
    local subasta = JA.PrecioSubasta(link, itemID) * (1 - JA.COMISION)

    local aviso = ""
    local conversion = JA.Conversion(itemID)
    if conversion then
        local unidad, conPrecio = JA.ValorUnidad(conversion.resultado)
        if not unidad then return nil end
        local nombre = C_Item.GetItemNameByID(conversion.resultado) or "otra cosa"
        local fabricado = unidad * conversion.saca / conversion.gasta
        if fabricado > math.max(vendedor, subasta) then
            return MARTILLO, ("Mejor fabricar %s: %s (sin fabricar: %s)"):format(nombre,
                JA.Dinero(fabricado), JA.Dinero(math.max(vendedor, subasta)))
        elseif conPrecio then
            aviso = (". Como %s: %s"):format(nombre, JA.Dinero(fabricado))
        else
            aviso = (". Sin precio de subasta de %s"):format(nombre)
        end
    end

    if subasta <= 0 then
        return DUDA, ("Sin precio de subasta. Vendedor: %s"):format(JA.Dinero(vendedor)) .. aviso
    end
    if subasta >= vendedor * VENTAJA then
        return SUBASTA, ("Mejor en subasta: %s (vendedor: %s)"):format(JA.Dinero(subasta), JA.Dinero(vendedor)) .. aviso
    end
    local casi = subasta > vendedor and ", casi igual" or ""
    return MONEDA, ("Mejor al vendedor: %s (subasta: %s%s)"):format(JA.Dinero(vendedor), JA.Dinero(subasta), casi) .. aviso
end

-- ----------------------------------------------------------------------------
-- MARCAS
-- ----------------------------------------------------------------------------

local repasar = false
local PintarTodos

local function Pintar(boton)
    local dato = botones[boton]
    local textura = dato.itemID and Consejo(dato.itemID, dato.link)
    if textura then
        dato.marca:SetTexture(textura)
        dato.marca:Show()
        return
    end
    dato.marca:Hide()
    if dato.itemID and not repasar and boton:IsVisible() then
        repasar = true
        C_Timer.After(1, PintarTodos)
    end
end

function PintarTodos()
    repasar = false
    for boton in pairs(botones) do Pintar(boton) end
end

-- Auctionator reutiliza los mismos botones para objetos distintos, así que el dato
-- se cambia siempre, también cuando el botón se queda vacío.
local function AlPonerObjeto(boton, info)
    local dato = botones[boton]
    if not dato then
        dato = { marca = boton:CreateTexture(nil, "OVERLAY", nil, 7) }
        dato.marca:SetSize(16, 16)
        dato.marca:SetPoint("TOPLEFT", 2, -2)
        botones[boton] = dato
    end
    dato.link = type(info) == "table" and info.itemLink or nil
    dato.itemID = type(info) == "table" and info.itemID or nil
    if not dato.itemID and dato.link then dato.itemID = C_Item.GetItemInfoInstant(dato.link) end
    Pintar(boton)
end

-- ----------------------------------------------------------------------------
-- TOOLTIP
-- ----------------------------------------------------------------------------

local function AlVerTooltip(tooltip)
    if tooltip ~= GameTooltip or not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return end
    local _, link, itemID = TooltipUtil.GetDisplayedItem(tooltip)
    if not itemID or (issecretvalue and issecretvalue(itemID)) then return end
    local _, texto = Consejo(itemID, link)
    if texto then tooltip:AddLine(texto, 1, 0.82, 0, true) end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AlVerTooltip)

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
