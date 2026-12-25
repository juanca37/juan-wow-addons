-- Mover Todo (move all)
-- Shift + right click on an item right-clicks every stack of it: with the vendor
-- open it sells them, with the bank it deposits or withdraws them, and with the
-- mailbox it attaches them. Without any of those windows it does nothing.

local JA = JuansAddons

local INTERACTION = Enum.PlayerInteractionType
local BUYBACK_SLOTS = 12 -- stacks kept in the vendor's buyback tab

local openInteraction -- which window is open: one of INTERACTION, or nil

-- Bags that go together: yours, the character bank and the account bank.
local function BagGroup(bag)
    local groups = { {}, {}, {} }
    for i = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do table.insert(groups[1], i) end
    for name, id in pairs(Enum.BagIndex) do
        if name:find("^CharacterBankTab_") then table.insert(groups[2], id) end
        if name:find("^AccountBankTab_") then table.insert(groups[3], id) end
    end
    for i, group in ipairs(groups) do
        if tContains(group, bag) then
            table.sort(group)
            return group, i == 1
        end
    end
end

-- Returns whether it can be moved and, for the bank, to which one.
local function Destination(fromBags)
    if openInteraction == INTERACTION.Merchant then
        return fromBags
    elseif openInteraction == INTERACTION.MailInfo then
        return fromBags and SendMailFrame and SendMailFrame:IsVisible()
    elseif openInteraction == INTERACTION.Banker then
        local activeBank = BankFrame and BankFrame.GetActiveBankType and BankFrame:GetActiveBankType()
        return true, fromBags and activeBank or nil
    elseif openInteraction == INTERACTION.AccountBanker then
        return true, fromBags and Enum.BankType.Account or nil
    elseif openInteraction == INTERACTION.CharacterBanker then
        return true
    end
    return false
end

local function MoveAll(bag, slot)
    local picked = C_Container.GetContainerItemInfo(bag, slot)
    local group, fromBags = BagGroup(bag)
    if not picked or not group then return end
    local canMove, bank = Destination(fromBags)
    if not canMove then return end

    local selling = openInteraction == INTERACTION.Merchant
    if selling and picked.hasNoValue then return end

    local stacks, units = 0, 0
    for _, b in ipairs(group) do
        for h = 1, C_Container.GetContainerNumSlots(b) do
            local info = C_Container.GetContainerItemInfo(b, h)
            if info and info.itemID == picked.itemID and not info.isLocked then
                C_Container.UseContainerItem(b, h, nil, bank)
                stacks, units = stacks + 1, units + (info.stackCount or 1)
            end
        end
    end

    if selling and stacks > 0 then
        local price = select(11, C_Item.GetItemInfo(picked.itemID)) or 0
        JA.Print(("vendido %s x%d por %s"):format(picked.hyperlink, units, JA.FormatMoney(price * units)))
        if stacks > BUYBACK_SLOTS then
            JA.Print(("son %d montones y solo puedes recomprar los últimos %d"):format(stacks, BUYBACK_SLOTS))
        end
    end
    -- Shift + click also opens the split stack window: not wanted here.
    C_Timer.After(0, function()
        if StackSplitFrame then StackSplitFrame:Hide() end
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
events:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
events:SetScript("OnEvent", function(_, event, interaction)
    if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        openInteraction = interaction
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        if interaction == openInteraction then openInteraction = nil end
    elseif C_AddOns.IsAddOnLoaded("MoveEmAll") then
        JA.Print("tienes Move 'em All, que hace lo mismo que Mover Todo. Quita uno de los dos; mientras, Mover Todo no actúa.")
    else
        hooksecurefunc("HandleModifiedItemClick", function(_, itemButton)
            if JA.IsFeatureEnabled("MoverTodo") and IsShiftKeyDown() and GetMouseButtonClicked() == "RightButton"
                and itemButton and itemButton.IsBagAndSlot and itemButton:IsBagAndSlot() then
                MoveAll(itemButton:GetBagAndSlot())
            end
        end)
    end
end)
