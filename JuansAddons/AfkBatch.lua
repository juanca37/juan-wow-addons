-- How much material keeps you crafting while you are away. The game marks you as
-- away after 5 minutes and logs you out 30 minutes later, so 35 by default.
-- JuansAddonsDB.afkMinutes = minutes chosen in the Settings tab

local JA = JuansAddons

local DEFAULT_MINUTES = 35
local MAIL = Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo or 17
local LAST_NORMAL_BAG = NUM_BAG_SLOTS or 4
local REAGENT_BAG = LAST_NORMAL_BAG + 1

local inMail = {} -- [itemID] = bought since you last opened the mailbox

function JA.AfkMinutes()
    return JuansAddonsDB and JuansAddonsDB.afkMinutes or DEFAULT_MINUTES
end

function JA.SetAfkMinutes(minutes)
    JuansAddonsDB = JuansAddonsDB or {}
    JuansAddonsDB.afkMinutes = math.min(math.max(minutes, 5), 240)
end

-- How many more units fit in the bags, leaving one slot free for what you craft.
-- nil if the game has not loaded the item yet.
local function Room(itemID)
    local maxStack = select(8, C_Item.GetItemInfo(itemID))
    if not maxStack then return nil end
    local last = select(17, C_Item.GetItemInfo(itemID)) and REAGENT_BAG or LAST_NORMAL_BAG
    local stacks, free = 0, 0
    for bag = 0, last do
        local slots, family = C_Container.GetContainerNumFreeSlots(bag)
        if bag == REAGENT_BAG or (family or 0) == 0 then free = free + (slots or 0) end
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID then stacks = stacks + maxStack - (info.stackCount or 1) end
        end
    end
    return stacks + math.max(free - 1, 0) * maxStack
end

-- { needed, have, mailed, missing, room } for crafting `conversion` out of a material
-- all that time, or nil if it takes several steps or the game does not say how long
-- each one takes.
function JA.AfkBatch(material, conversion)
    local recipe = JA.Recipe(conversion.result)
    local seconds = JA.CraftSeconds(conversion.result)
    if not seconds or not recipe.reagents[material] then return nil end
    local room = Room(material)
    if not room then return nil end
    local needed = math.floor(JA.AfkMinutes() * 60 / seconds) * recipe.reagents[material]
    local have, mailed = C_Item.GetItemCount(material) or 0, inMail[material] or 0
    return { needed = needed, have = have, mailed = mailed, missing = math.max(needed - have - mailed, 0),
        room = math.max(room - mailed, 0) }
end

local purchase
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
    purchase = { itemID = itemID, quantity = quantity }
end)

local events = CreateFrame("Frame")
events:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED")
events:RegisterEvent("COMMODITY_PURCHASE_FAILED")
events:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
events:SetScript("OnEvent", function(_, event, interaction)
    if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        if interaction == MAIL then wipe(inMail) end
        return
    end
    if event == "COMMODITY_PURCHASE_SUCCEEDED" and purchase then
        inMail[purchase.itemID] = (inMail[purchase.itemID] or 0) + purchase.quantity
    end
    purchase = nil
end)
