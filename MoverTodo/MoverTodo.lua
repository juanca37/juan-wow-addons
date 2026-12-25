-- Mover Todo
-- Mayús + clic derecho en un objeto hace clic derecho en todos sus montones:
-- con el vendedor abierto los vende, con el banco los guarda o los saca, y con
-- el correo los adjunta a la carta. Sin ninguna de esas ventanas no hace nada.

local JA = JuansAddons

local TIPO = Enum.PlayerInteractionType
local RECOMPRA = 12 -- montones que guarda la pestaña de recompra del vendedor

local abierta -- con qué ventana estás: uno de los TIPO, o nil

-- Bolsas que van juntas: las tuyas, el banco del personaje y el de la cuenta.
local function Grupo(bolsa)
    local grupos = { {}, {}, {} }
    for i = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do table.insert(grupos[1], i) end
    for nombre, id in pairs(Enum.BagIndex) do
        if nombre:find("^CharacterBankTab_") then table.insert(grupos[2], id) end
        if nombre:find("^AccountBankTab_") then table.insert(grupos[3], id) end
    end
    for i, grupo in ipairs(grupos) do
        if tContains(grupo, bolsa) then
            table.sort(grupo)
            return grupo, i == 1
        end
    end
end

-- Devuelve si se puede mover y, para el banco, a cuál.
local function Destino(desdeBolsas)
    if abierta == TIPO.Merchant then
        return desdeBolsas
    elseif abierta == TIPO.MailInfo then
        return desdeBolsas and SendMailFrame and SendMailFrame:IsVisible()
    elseif abierta == TIPO.Banker then
        local activo = BankFrame and BankFrame.GetActiveBankType and BankFrame:GetActiveBankType()
        return true, desdeBolsas and activo or nil
    elseif abierta == TIPO.AccountBanker then
        return true, desdeBolsas and Enum.BankType.Account or nil
    elseif abierta == TIPO.CharacterBanker then
        return true
    end
    return false
end

local function MoverTodos(bolsa, hueco)
    local elegido = C_Container.GetContainerItemInfo(bolsa, hueco)
    local grupo, desdeBolsas = Grupo(bolsa)
    if not elegido or not grupo then return end
    local puede, banco = Destino(desdeBolsas)
    if not puede then return end

    local vender = abierta == TIPO.Merchant
    if vender and elegido.hasNoValue then return end

    local montones, unidades = 0, 0
    for _, b in ipairs(grupo) do
        for h = 1, C_Container.GetContainerNumSlots(b) do
            local info = C_Container.GetContainerItemInfo(b, h)
            if info and info.itemID == elegido.itemID and not info.isLocked then
                C_Container.UseContainerItem(b, h, nil, banco)
                montones, unidades = montones + 1, unidades + (info.stackCount or 1)
            end
        end
    end

    if vender and montones > 0 then
        local precio = select(11, C_Item.GetItemInfo(elegido.itemID)) or 0
        JA.Mensaje(("vendido %s x%d por %s"):format(elegido.hyperlink, unidades, JA.Dinero(precio * unidades)))
        if montones > RECOMPRA then
            JA.Mensaje(("son %d montones y solo puedes recomprar los últimos %d"):format(montones, RECOMPRA))
        end
    end
    -- Mayús + clic también abre la ventana de separar montones: aquí sobra.
    C_Timer.After(0, function()
        if StackSplitFrame then StackSplitFrame:Hide() end
    end)
end

local eventos = CreateFrame("Frame")
eventos:RegisterEvent("PLAYER_LOGIN")
eventos:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
eventos:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
eventos:SetScript("OnEvent", function(_, evento, tipo)
    if evento == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        abierta = tipo
    elseif evento == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        if tipo == abierta then abierta = nil end
    elseif C_AddOns.IsAddOnLoaded("MoveEmAll") then
        JA.Mensaje("tienes Move 'em All, que hace lo mismo que Mover Todo. Quita uno de los dos; mientras, Mover Todo no actúa.")
    else
        hooksecurefunc("HandleModifiedItemClick", function(_, sitio)
            if IsShiftKeyDown() and GetMouseButtonClicked() == "RightButton"
                and sitio and sitio.IsBagAndSlot and sitio:IsBagAndSlot() then
                MoverTodos(sitio:GetBagAndSlot())
            end
        end)
    end
end)
