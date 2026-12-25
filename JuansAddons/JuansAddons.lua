-- Juan's Addons: pieza común.
-- Aquí vive el cálculo del valor, para que todos los addons den la misma cifra.

local NOMBRE = ...

JuansAddons = {}
local JA = JuansAddons

JA.COMISION = 0.05 -- comisión de la casa de subastas sobre el precio de venta

local GRIS = 0
local VENTANAS = { "ContainerFrameCombinedBags", "ContainerFrame1" }
local OTRAS_BOLSAS = { "Baganator", "Bagnon", "BetterBags", "AdiBags", "ArkInventory", "VoidBags" }

function JA.Mensaje(texto)
    print("|cffffd100Juan's Addons:|r " .. texto)
end

function JA.Dinero(cobre)
    return GetMoneyString(math.floor(cobre), true)
end

-- ----------------------------------------------------------------------------
-- VALOR
-- ----------------------------------------------------------------------------

-- La API de Auctionator, o nil si no está instalado.
function JA.Auctionator()
    return Auctionator and Auctionator.API and Auctionator.API.v1
end

-- Precio por unidad en Auctionator, o 0 si no lo tiene.
function JA.PrecioSubasta(link, itemID)
    local api = JA.Auctionator()
    if not api then return 0 end
    local ok, precio
    if link and not (issecretvalue and issecretvalue(link)) then
        ok, precio = pcall(api.GetAuctionPriceByItemLink, NOMBRE, link)
    else
        ok, precio = pcall(api.GetAuctionPriceByItemID, NOMBRE, itemID)
    end
    return ok and type(precio) == "number" and precio or 0
end

function JA.SinComision(bruto)
    return bruto - math.ceil(bruto * JA.COMISION)
end

-- Lo que más te dan por una unidad: el vendedor o la subasta sin la comisión.
-- El segundo valor dice si Auctionator tiene precio. nil si el juego aún no ha
-- cargado el objeto.
function JA.ValorUnidad(itemID, link)
    local vendedor = select(11, C_Item.GetItemInfo(itemID))
    if not vendedor then
        C_Item.RequestLoadItemDataByID(itemID)
        return nil
    end
    local subasta = JA.PrecioSubasta(link, itemID)
    return math.max(vendedor, subasta * (1 - JA.COMISION)), subasta > 0
end

local function ValorEnBruto(info)
    local cantidad = info.stackCount or 1
    local vendedor = select(11, C_Item.GetItemInfo(info.itemID))
    if not vendedor then
        C_Item.RequestLoadItemDataByID(info.itemID)
        return nil
    end
    local mejor = vendedor * cantidad
    if not info.isBound and info.quality ~= GRIS then
        mejor = math.max(mejor, JA.SinComision(JA.PrecioSubasta(info.hyperlink, info.itemID) * cantidad))
    end
    return mejor
end

-- Valor de un montón. Los ligados y los grises van a precio de vendedor, y los
-- materiales con conversión (Conversiones.lua) valen lo que se fabrica con ellos.
-- El segundo valor, solo si hay conversión, es lo que valdría en bruto.
-- Devuelve nil si el juego aún no ha cargado algún objeto.
function JA.ValorMonton(info)
    local bruto = ValorEnBruto(info)
    if not bruto then return nil end
    local conversion = not info.isBound and JA.Conversion(info.itemID)
    if not conversion then return bruto end

    local unidad, conPrecio = JA.ValorUnidad(conversion.resultado)
    if not unidad then return nil end
    local fabricado = unidad * (info.stackCount or 1) * conversion.saca / conversion.gasta
    -- Sin precio de subasta del resultado no se puede comparar: vale lo que más.
    if not conPrecio and fabricado < bruto then return bruto end
    return fabricado, bruto
end

-- ----------------------------------------------------------------------------
-- VENTANA DE BOLSAS
-- ----------------------------------------------------------------------------

-- Ventanas de bolsas de Blizzard y la franja del dinero de cada una:
-- { { ventana = marco, dinero = marco }, ... }. Vacía si usas otro addon de bolsas.
function JA.VentanasBolsa()
    local lista = {}
    for _, nombre in ipairs(OTRAS_BOLSAS) do
        if C_AddOns.IsAddOnLoaded(nombre) then return lista end
    end
    for _, nombre in ipairs(VENTANAS) do
        local ventana = _G[nombre]
        local dinero = ventana and (_G[nombre .. "MoneyFrame"] or ventana.MoneyFrame)
        if dinero then lista[#lista + 1] = { ventana = ventana, dinero = dinero } end
    end
    return lista
end

-- ----------------------------------------------------------------------------
-- VERSIÓN: un mensaje al entrar, para saber qué está cargado
-- ----------------------------------------------------------------------------

local eventos = CreateFrame("Frame")
eventos:RegisterEvent("PLAYER_LOGIN")
eventos:SetScript("OnEvent", function()
    local version = C_AddOns.GetAddOnMetadata(NOMBRE, "Version") or "?"
    local cargados = {}
    for _, addon in ipairs({ "MejorValorBolsa", "MenosValor", "MoverTodo", "CorreoConHueco", "CalculadoraCompra", "DondeVender", "HistorialMateriales" }) do
        if C_AddOns.IsAddOnLoaded(addon) then
            cargados[#cargados + 1] = C_AddOns.GetAddOnMetadata(addon, "Title")
        end
    end
    JA.Mensaje(version .. (#cargados > 0 and " (" .. table.concat(cargados, ", ") .. ")" or ""))
end)
