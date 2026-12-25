-- Menos Valor
-- Un botón en la bolsa que marca el montón que menos vale, para hacer sitio.
-- Solo lo señala: tirarlo o venderlo es cosa tuya.

local JA = JuansAddons

local ULTIMA_NORMAL = NUM_BAG_SLOTS or 4 -- sin la bolsa de componentes
local MISION = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
-- Herramientas: valen poquísimo, pero no son basura.
local HERRAMIENTAS = {
    [2901] = true,  -- pico de minero
    [7005] = true,  -- cuchillo de desollar
    [5956] = true,  -- martillo de herrero
    [6219] = true,  -- llave de ingeniero
    [10498] = true, -- microajustador giromático
    [6256] = true, [6365] = true, [6367] = true, -- cañas de pescar
}

local marca          -- marco rojo que se pone encima del hueco
local marcado        -- { bolsa, hueco, itemID, cantidad }

local function EsDeMision(bolsa, hueco, itemID)
    if select(6, C_Item.GetItemInfoInstant(itemID)) == MISION then return true end
    local mision = C_Container.GetContainerItemQuestInfo(bolsa, hueco)
    return mision and (mision.isQuestItem or mision.questID) and true or false
end

-- Montones de menos a más valor. Lo que no tiene precio (piedra de hogar,
-- llaves...) no entra: que no valga nada no quiere decir que sobre.
local function MontonesPorValor()
    local lista, faltan = {}, false
    for bolsa = 0, ULTIMA_NORMAL do
        for hueco = 1, C_Container.GetContainerNumSlots(bolsa) do
            local info = C_Container.GetContainerItemInfo(bolsa, hueco)
            if info and not info.isLocked and not HERRAMIENTAS[info.itemID]
                and not EsDeMision(bolsa, hueco, info.itemID) then
                local mejor = JA.ValorMonton(info)
                if not mejor then
                    faltan = true
                elseif mejor > 0 then
                    lista[#lista + 1] = { bolsa = bolsa, hueco = hueco, itemID = info.itemID,
                        cantidad = info.stackCount or 1, link = info.hyperlink, valor = mejor }
                end
            end
        end
    end
    table.sort(lista, function(a, b)
        if a.valor ~= b.valor then return a.valor < b.valor end
        if a.bolsa ~= b.bolsa then return a.bolsa < b.bolsa end
        return a.hueco < b.hueco
    end)
    return lista, faltan
end

local function BuscarHueco(bolsa, hueco)
    local ventanas = { ContainerFrameCombinedBags }
    for i = 1, NUM_CONTAINER_FRAMES or 0 do
        ventanas[#ventanas + 1] = _G["ContainerFrame" .. i]
    end
    for _, ventana in ipairs(ventanas) do
        if ventana:IsShown() then
            for _, boton in ventana:EnumerateValidItems() do
                if boton:GetBagID() == bolsa and boton:GetID() == hueco then return boton end
            end
        end
    end
end

local function QuitarMarca()
    marcado = nil
    if marca then marca:Hide() end
end

local function CrearMarca()
    marca = CreateFrame("Frame")
    local fondo = marca:CreateTexture(nil, "OVERLAY")
    fondo:SetAllPoints()
    fondo:SetColorTexture(1, 0.1, 0.1, 0.35)
    for _, lado in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local borde = marca:CreateTexture(nil, "OVERLAY", nil, 1)
        borde:SetColorTexture(1, 0.15, 0.15, 1)
        borde:SetPoint(lado[1])
        borde:SetPoint(lado[2])
        borde:SetSize(3, 3)
    end
end

-- Si el montón ya no está, la marca sobra.
local function RevisarMarca()
    if not marcado then return end
    local info = C_Container.GetContainerItemInfo(marcado.bolsa, marcado.hueco)
    if not info or info.itemID ~= marcado.itemID or (info.stackCount or 1) ~= marcado.cantidad then
        QuitarMarca()
    end
end

-- Cada clic marca el siguiente más barato, por si el primero lo quieres guardar.
local function MarcarSiguiente()
    local lista, faltan = MontonesPorValor()
    if faltan then
        JA.Mensaje("el juego aún está cargando tus objetos, prueba en unos segundos.")
        return
    end
    local puesto = 1
    for i, monton in ipairs(lista) do
        if marcado and monton.bolsa == marcado.bolsa and monton.hueco == marcado.hueco then
            puesto = i % #lista + 1
        end
    end
    QuitarMarca()
    local monton = lista[puesto]
    if not monton then
        JA.Mensaje("no llevas nada con precio.")
        return
    end
    marcado = monton
    local boton = BuscarHueco(monton.bolsa, monton.hueco)
    if boton then
        if not marca then CrearMarca() end
        marca:SetParent(boton)
        marca:ClearAllPoints()
        marca:SetAllPoints(boton)
        marca:SetFrameLevel(boton:GetFrameLevel() + 5)
        marca:Show()
    end
    JA.Mensaje(("%s: %s x%d, %s"):format(puesto == 1 and "Lo que menos vale" or ("Puesto " .. puesto .. " de los que menos valen"),
        monton.link or C_Item.GetItemNameByID(monton.itemID) or "?", monton.cantidad,
        JA.Dinero(monton.valor)))
end

local function CrearBoton(padre, dinero)
    local boton = CreateFrame("Button", nil, padre)
    boton:SetSize(14, 14)
    boton:SetPoint("LEFT", dinero, "LEFT", 8, 0)
    boton:SetFrameLevel(dinero:GetFrameLevel() + 1)
    boton:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    boton:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Highlight")
    boton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    boton:SetScript("OnClick", function(_, tecla)
        if tecla == "RightButton" then QuitarMarca() else MarcarSiguiente() end
    end)
    boton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:AddLine("Marcar lo que menos vale")
        GameTooltip:AddLine("Clic: marca el montón más barato; otro clic, el siguiente", 0.5, 0.8, 1)
        GameTooltip:AddLine("Clic derecho: quitar la marca", 0.5, 0.8, 1)
        GameTooltip:Show()
    end)
    boton:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local eventos = CreateFrame("Frame")
eventos:RegisterEvent("PLAYER_LOGIN")
eventos:RegisterEvent("BAG_UPDATE_DELAYED")
eventos:SetScript("OnEvent", function(_, evento)
    if evento == "BAG_UPDATE_DELAYED" then
        RevisarMarca()
        return
    end
    for _, bolsa in ipairs(JA.VentanasBolsa()) do
        CrearBoton(bolsa.ventana, bolsa.dinero)
        bolsa.ventana:HookScript("OnHide", QuitarMarca)
    end
end)

-- /menosvalor: lo mismo que el botón, por si usas otro addon de bolsas.
SLASH_MENOSVALOR1 = "/menosvalor"
SlashCmdList["MENOSVALOR"] = MarcarSiguiente
