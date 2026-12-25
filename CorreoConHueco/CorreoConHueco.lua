-- Correo Con Hueco (mail with a free slot)
-- The mailbox "Open All" button fills the bags completely, and with full bags you
-- cannot craft. This always keeps one slot free: when only one is left it still
-- takes gold and whatever fits in stacks you already have, and leaves the rest.
-- Taking things by hand works as usual.

local JA = JuansAddons

local SLOTS_TO_KEEP = 1
local LAST_NORMAL_BAG = NUM_BAG_SLOTS or 4
local REAGENT_BAG = LAST_NORMAL_BAG + 1 -- the reagent bag

local leftBehind = false

local function FreeSlots(first, last)
    local free = 0
    for bag = first, last do
        free = free + (C_Container.GetContainerNumFreeSlots(bag) or 0)
    end
    return free
end

-- Does all of it fit in the partial stacks of that item?
local function FitsInStacks(itemID, quantity)
    local maxStack = select(8, C_Item.GetItemInfo(itemID))
    if not maxStack then return false end
    local room = 0
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or LAST_NORMAL_BAG do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID then
                room = room + maxStack - (info.stackCount or 1)
            end
        end
    end
    return room >= quantity
end

local function ShouldLeave(mail, attachment)
    if not JA.IsFeatureEnabled("CorreoConHueco") then return false end
    if FreeSlots(0, LAST_NORMAL_BAG) > SLOTS_TO_KEEP then return false end
    if C_Mail.HasInboxMoney(mail) or not HasInboxItem(mail, attachment) then return false end
    local _, itemID, _, quantity = GetInboxItem(mail, attachment)
    if not itemID then return false end
    if FitsInStacks(itemID, quantity or 1) then return false end
    local isReagent = select(17, C_Item.GetItemInfo(itemID))
    return not (isReagent and FreeSlots(REAGENT_BAG, REAGENT_BAG) > 0)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    local button = OpenAllMail
    if not button or not button.ShouldSkipCurrentAttachment then return end

    local original = button.ShouldSkipCurrentAttachment
    button.ShouldSkipCurrentAttachment = function(self)
        if original(self) then return true end
        if ShouldLeave(self.mailIndex, self.attachmentIndex) then
            leftBehind = true
            return true
        end
        return false
    end

    hooksecurefunc(button, "StopOpening", function()
        if leftBehind then
            leftBehind = false
            JA.Print("he dejado " .. SLOTS_TO_KEEP .. " hueco libre; quedan cosas en el correo.")
        end
    end)
end)
