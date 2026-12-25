-- Historial de Materiales: se entera de lo que compras, vendes y picas.

local _, H = ...

local COMERCIANTE = Enum.PlayerInteractionType.Merchant
local ESPERA = 5 -- segundos que puede tardar en llegar el oro

-- ----------------------------------------------------------------------------
-- COMPRAS EN LA SUBASTA
-- ----------------------------------------------------------------------------

local precioTotal -- el último total que ha confirmado la subasta
local compra      -- { material, n, coste } a la espera de que se complete

hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function() precioTotal = nil end)
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(objeto, n)
    compra = precioTotal and H.EsMaterial(objeto) and { material = objeto, n = n, coste = precioTotal } or nil
end)

-- ----------------------------------------------------------------------------
-- VENTAS AL VENDEDOR
-- ----------------------------------------------------------------------------

local vendiendo = false
local porVender = {}  -- [id único del montón] = { bolsa, hueco, objeto, n, ingreso }
local enCursor        -- lo último que has cogido de la bolsa
local porRecomprar = {} -- { { objeto, n, precio, hasta }, ... }

local function IdMonton(bolsa, hueco)
    local sitio = ItemLocation:CreateFromBagAndSlot(bolsa, hueco)
    return C_Item.DoesItemExist(sitio) and C_Item.GetItemGUID(sitio) or nil
end

local function Monton(bolsa, hueco)
    local info = C_Container.GetContainerItemInfo(bolsa, hueco)
    if not info or info.hasNoValue or not H.Origen(info.itemID) then return nil end
    local precio = select(11, C_Item.GetItemInfo(info.itemID)) or 0
    local n = info.stackCount or 1
    return { id = IdMonton(bolsa, hueco), bolsa = bolsa, hueco = hueco, objeto = info.itemID, n = n, ingreso = precio * n }
end

local function Apuntar(monton)
    if vendiendo and monton and monton.id then porVender[monton.id] = monton end
end

-- La venta vale cuando el montón ya no está en su hueco.
local function ComprobarVentas()
    for id, m in pairs(porVender) do
        if IdMonton(m.bolsa, m.hueco) ~= id then
            porVender[id] = nil
            H.Vender(m.objeto, m.n, m.ingreso, "vendedor")
        end
    end
end

hooksecurefunc(C_Container, "UseContainerItem", function(bolsa, hueco)
    if vendiendo then Apuntar(Monton(bolsa, hueco)) end
end)
hooksecurefunc(C_Container, "PickupContainerItem", function(bolsa, hueco)
    enCursor = vendiendo and Monton(bolsa, hueco) or nil
end)
local function SoltarEnVendedor()
    Apuntar(enCursor)
    enCursor = nil
end
hooksecurefunc("PickupMerchantItem", SoltarEnVendedor)
hooksecurefunc("SellCursorItem", SoltarEnVendedor)

hooksecurefunc("BuybackItem", function(indice)
    local _, _, precio, n = GetBuybackItemInfo(indice)
    local link = GetBuybackItemLink(indice)
    local objeto = link and C_Item.GetItemInfoInstant(link)
    if objeto and precio and n and H.Origen(objeto) then
        porRecomprar[#porRecomprar + 1] = { objeto = objeto, n = n, precio = precio, hasta = GetTime() + ESPERA }
    end
end)

-- ----------------------------------------------------------------------------
-- VENTAS EN LA SUBASTA
-- ----------------------------------------------------------------------------

local cobro -- { objeto, n, ingreso, dinero, hasta } a la espera de que llegue el oro

-- La factura solo trae el nombre, así que se busca entre lo que se sigue.
local function PorNombre(nombre)
    for _, material in ipairs(JuansAddons.Materiales()) do
        if C_Item.GetItemNameByID(material) == nombre then return material end
        for resultado in pairs(JuansAddons.OpcionesDe(material)) do
            if C_Item.GetItemNameByID(resultado) == nombre then return resultado end
        end
    end
end

local function AlCobrar(indice)
    local tipo, nombre, _, bruto, _, _, comision, _, _, _, n = GetInboxInvoiceInfo(indice)
    local dinero = select(5, GetInboxHeaderInfo(indice)) or 0
    if tipo ~= "seller" or dinero <= 0 then return end
    local objeto = PorNombre(nombre)
    cobro = objeto and { objeto = objeto, n = math.max(n or 1, 1), ingreso = bruto - (comision or 0),
        dinero = dinero, hasta = GetTime() + ESPERA } or nil
end

for _, nombre in ipairs({ "TakeInboxMoney", "AutoLootMailItem" }) do
    if type(_G[nombre]) == "function" then hooksecurefunc(nombre, AlCobrar) end
end

-- El oro que entra o sale confirma el cobro del buzón y las recompras.
local oro
local function CambioDeOro()
    local ahora = GetMoney()
    local cambio = ahora - (oro or ahora)
    oro = ahora
    if cobro and cambio > 0 and cambio >= cobro.dinero then
        if GetTime() <= cobro.hasta then H.Vender(cobro.objeto, cobro.n, cobro.ingreso, "subasta") end
        cobro = nil
    end
    for i = #porRecomprar, 1, -1 do
        local r = porRecomprar[i]
        if GetTime() > r.hasta then
            table.remove(porRecomprar, i)
        elseif cambio == -r.precio then
            table.remove(porRecomprar, i)
            H.Recomprar(r.objeto, r.n)
            cambio = 0
        end
    end
end

-- ----------------------------------------------------------------------------
-- LO PICADO Y LO QUE YA TENÍAS
-- ----------------------------------------------------------------------------

-- "Recibes botín: %s x%d." se convierte en un patrón para sacar el enlace y la cantidad.
local function Patron(formato)
    formato = formato:gsub("%%%d%$", "%%"):gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    return "^" .. formato:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "$"
end
local BOTIN_VARIOS, BOTIN_UNO = Patron(LOOT_ITEM_SELF_MULTIPLE), Patron(LOOT_ITEM_SELF)

local function AlRecogerBotin(texto)
    if issecretvalue and issecretvalue(texto) then return end
    local link, n = texto:match(BOTIN_VARIOS)
    if not link then link, n = texto:match(BOTIN_UNO), 1 end
    local objeto = link and tonumber(link:match("item:(%d+)"))
    if objeto and H.EsMaterial(objeto) then H.Libre(objeto, tonumber(n)) end
end

-- La primera vez que se sigue un material, lo que ya llevas encima no tiene coste.
local function ApuntarPrevio()
    local db = H.DB()
    for _, material in ipairs(JuansAddons.Materiales()) do
        if not db.previo[material] then
            db.previo[material] = true
            local n = C_Item.GetItemCount(material, true) or 0
            local conversion = JuansAddons.Conversion(material)
            if conversion then
                n = n + (C_Item.GetItemCount(conversion.resultado, true) or 0) * conversion.gasta / conversion.saca
            end
            H.Libre(material, n, true)
        end
    end
end

-- Lo mismo con lo que ya tenías en la subasta.
local function ApuntarPrevioSubasta()
    local db = H.DB()
    if db.previoSubasta or C_AuctionHouse.GetNumOwnedAuctions() == 0 then return end
    db.previoSubasta = true
    for i = 1, C_AuctionHouse.GetNumOwnedAuctions() do
        local info = C_AuctionHouse.GetOwnedAuctionInfo(i)
        local material, razon
        if info then material, razon = H.Origen(info.itemKey.itemID) end
        if material then H.Libre(material, (info.quantity or 0) * razon, true) end
    end
end

-- ----------------------------------------------------------------------------

local eventos = CreateFrame("Frame")
for _, evento in ipairs({ "PLAYER_LOGIN", "PLAYER_MONEY", "CHAT_MSG_LOOT", "BAG_UPDATE_DELAYED", "MERCHANT_UPDATE",
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "OWNED_AUCTIONS_UPDATED",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED" }) do
    eventos:RegisterEvent(evento)
end
eventos:SetScript("OnEvent", function(_, evento, a, b)
    if evento == "PLAYER_LOGIN" then
        oro = GetMoney()
        C_Timer.After(3, ApuntarPrevio) -- las bolsas tardan un poco en estar listas
    elseif evento == "PLAYER_MONEY" then
        CambioDeOro()
    elseif evento == "CHAT_MSG_LOOT" then
        AlRecogerBotin(a)
    elseif evento == "BAG_UPDATE_DELAYED" or evento == "MERCHANT_UPDATE" then
        ComprobarVentas()
    elseif evento == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        if a == COMERCIANTE then
            wipe(porVender)
            vendiendo = true
        end
    elseif evento == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        -- Lo último que vendes puede confirmarse con la ventana ya cerrada.
        if a == COMERCIANTE then vendiendo = false end
    elseif evento == "OWNED_AUCTIONS_UPDATED" then
        ApuntarPrevioSubasta()
    elseif evento == "COMMODITY_PRICE_UPDATED" then
        precioTotal = b
    elseif evento == "COMMODITY_PURCHASE_SUCCEEDED" then
        if compra then H.Comprar(compra.material, compra.n, compra.coste) end
        compra = nil
    elseif evento == "COMMODITY_PURCHASE_FAILED" then
        compra = nil
    end
end)
