-- Menos Valor (least value)
-- A bag button that marks the least valuable stack, to make room.
-- It only points at it: deleting or selling it is up to you.

local JA = JuansAddons

local LAST_NORMAL_BAG = NUM_BAG_SLOTS or 4 -- without the reagent bag
local QUEST_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
-- Tools: worth next to nothing, but not junk.
local TOOLS = {
    [2901] = true, -- mining pick
    [7005] = true, -- skinning knife
    [5956] = true, -- blacksmith hammer
    [6219] = true, -- arclight spanner
    [10498] = true, -- gyromatic micro-adjustor
    [6256] = true, [6365] = true, [6367] = true, -- fishing poles
}

local marker -- red frame drawn over the slot
local marked -- { bag, slot, itemID, quantity }

local function IsQuestItem(bag, slot, itemID)
    if select(6, C_Item.GetItemInfoInstant(itemID)) == QUEST_CLASS then return true end
    local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
    return quest and (quest.isQuestItem or quest.questID) and true or false
end

-- Why the auction price of a stack does not count, or "".
local function Reason(info)
    if info.quality == JA.POOR_QUALITY then return " al vendedor (es gris, la subasta no cuenta)" end
    if info.isBound then return " al vendedor (está ligado)" end
    return ""
end

-- Stacks from least to most valuable. Items with no price (hearthstone, keys...)
-- are left out: being worth nothing does not make them disposable.
local function StacksByValue()
    local list, missing = {}, false
    for bag = 0, LAST_NORMAL_BAG do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and not info.isLocked and not TOOLS[info.itemID]
                and not IsQuestItem(bag, slot, info.itemID) then
                local best = JA.StackValue(info)
                if not best then
                    missing = true
                elseif best > 0 then
                    list[#list + 1] = { bag = bag, slot = slot, itemID = info.itemID,
                        quantity = info.stackCount or 1, link = info.hyperlink, value = best,
                        reason = Reason(info) }
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.value ~= b.value then return a.value < b.value end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return list, missing
end

local function FindSlotButton(bag, slot)
    local windows = { ContainerFrameCombinedBags }
    for i = 1, NUM_CONTAINER_FRAMES or 0 do
        windows[#windows + 1] = _G["ContainerFrame" .. i]
    end
    for _, window in ipairs(windows) do
        if window:IsShown() then
            for _, button in window:EnumerateValidItems() do
                if button:GetBagID() == bag and button:GetID() == slot then return button end
            end
        end
    end
end

local function ClearMark()
    marked = nil
    if marker then marker:Hide() end
end

local function CreateMarker()
    marker = CreateFrame("Frame")
    local background = marker:CreateTexture(nil, "OVERLAY")
    background:SetAllPoints()
    background:SetColorTexture(1, 0.1, 0.1, 0.35)
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local border = marker:CreateTexture(nil, "OVERLAY", nil, 1)
        border:SetColorTexture(1, 0.15, 0.15, 1)
        border:SetPoint(side[1])
        border:SetPoint(side[2])
        border:SetSize(3, 3)
    end
end

-- If the stack is gone, so is the mark.
local function ValidateMark()
    if not marked then return end
    local info = C_Container.GetContainerItemInfo(marked.bag, marked.slot)
    if not info or info.itemID ~= marked.itemID or (info.stackCount or 1) ~= marked.quantity then
        ClearMark()
    end
end

-- Each click marks the next cheapest one, in case you want to keep the first.
local function MarkNext()
    local list, missing = StacksByValue()
    if missing then
        JA.Print("el juego aún está cargando tus objetos, prueba en unos segundos.")
        return
    end
    local rank = 1
    for i, stack in ipairs(list) do
        if marked and stack.bag == marked.bag and stack.slot == marked.slot then
            rank = i % #list + 1
        end
    end
    ClearMark()
    local stack = list[rank]
    if not stack then
        JA.Print("no llevas nada con precio.")
        return
    end
    marked = stack
    local button = FindSlotButton(stack.bag, stack.slot)
    if button then
        if not marker then CreateMarker() end
        marker:SetParent(button)
        marker:ClearAllPoints()
        marker:SetAllPoints(button)
        marker:SetFrameLevel(button:GetFrameLevel() + 5)
        marker:Show()
    end
    JA.Print(("%s: %s x%d, %s%s"):format(rank == 1 and "Lo que menos vale" or ("Puesto " .. rank .. " de los que menos valen"),
        stack.link or C_Item.GetItemNameByID(stack.itemID) or "?", stack.quantity,
        JA.FormatMoney(stack.value), stack.reason))
end

local buttons = {}

local function CreateButton(parent, money)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(14, 14)
    button:SetPoint("LEFT", money, "LEFT", 8, 0)
    button:SetFrameLevel(money:GetFrameLevel() + 1)
    button:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    button:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Highlight")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then ClearMark() else MarkNext() end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:AddLine("Marcar lo que menos vale")
        GameTooltip:AddLine("Clic: marca el montón más barato; otro clic, el siguiente", 0.5, 0.8, 1)
        GameTooltip:AddLine("Clic derecho: quitar la marca", 0.5, 0.8, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    buttons[#buttons + 1] = button
end

local function OnToggled()
    local enabled = JA.IsFeatureEnabled("MenosValor")
    for _, button in ipairs(buttons) do button:SetShown(enabled) end
    if not enabled then ClearMark() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:SetScript("OnEvent", function(_, event)
    if event == "BAG_UPDATE_DELAYED" then
        ValidateMark()
        return
    end
    for _, bag in ipairs(JA.BagWindows()) do
        CreateButton(bag.window, bag.money)
        bag.window:HookScript("OnHide", ClearMark)
    end
    OnToggled()
    JA.OnFeatureToggled("MenosValor", OnToggled)
end)

-- /menosvalor: same as the button, in case you use another bag addon.
SLASH_MENOSVALOR1 = "/menosvalor"
SlashCmdList["MENOSVALOR"] = function()
    if JA.IsFeatureEnabled("MenosValor") then
        MarkNext()
    else
        JA.Print("Menos Valor está apagado. Se enciende en /juan, en Ajustes.")
    end
end
