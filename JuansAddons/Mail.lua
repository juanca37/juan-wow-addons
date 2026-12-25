-- What is waiting in the mailbox. The game only shows it while the mailbox is open,
-- so the last contents seen are kept and whatever you buy afterwards is added.
-- JuansAddonsDB.mail = { [character] = { items = { [itemID] = { n, link } }, more } }
--   more: true if there was more mail than the game shows at once

local JA = JuansAddons

local MAIL = Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo or 17
local MAX_ATTACHMENTS = ATTACHMENTS_MAX_RECEIVE or 16

local function Mail()
    JuansAddonsDB = JuansAddonsDB or {}
    JuansAddonsDB.mail = JuansAddonsDB.mail or {}
    local character = UnitGUID("player")
    JuansAddonsDB.mail[character] = JuansAddonsDB.mail[character] or { items = {} }
    return JuansAddonsDB.mail[character]
end

local function Add(itemID, n, link)
    local items = Mail().items
    items[itemID] = items[itemID] or { n = 0 }
    items[itemID].n = items[itemID].n + n
    items[itemID].link = link or items[itemID].link
end

-- Mail you have to pay for is left out: it is not yours yet.
local function ReadInbox()
    local shown, total = GetInboxNumItems()
    local mail = Mail()
    mail.items, mail.more = {}, (total or 0) > (shown or 0) or nil
    for index = 1, shown or 0 do
        local _, _, _, _, _, toPay = GetInboxHeaderInfo(index)
        for slot = 1, (toPay or 0) == 0 and MAX_ATTACHMENTS or 0 do
            local _, itemID, _, n = GetInboxItem(index, slot)
            if itemID then Add(itemID, n or 1, GetInboxItemLink(index, slot)) end
        end
    end
end

-- How many of an item are waiting in the mailbox.
function JA.MailCount(itemID)
    local item = Mail().items[itemID]
    return item and item.n or 0
end

-- What the items are worth, like JA.BagValue, plus `more`; nil if there are none.
function JA.MailValue()
    local mail, stacks = Mail(), {}
    for itemID, item in pairs(mail.items) do
        stacks[#stacks + 1] = { itemID = itemID, stackCount = item.n, hyperlink = item.link,
            quality = select(3, C_Item.GetItemInfo(itemID)) }
    end
    if #stacks == 0 then return nil end
    local value = JA.BagValue(stacks)
    value.more = mail.more
    return value
end

local purchase
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
    purchase = { itemID = itemID, quantity = quantity }
end)

local opened = false -- before the first visit the game may report an empty inbox
local events = CreateFrame("Frame")
events:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED")
events:RegisterEvent("COMMODITY_PURCHASE_FAILED")
events:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
events:RegisterEvent("MAIL_INBOX_UPDATE")
events:SetScript("OnEvent", function(_, event, interaction)
    if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        opened = opened or interaction == MAIL
    elseif event == "MAIL_INBOX_UPDATE" then
        if opened then ReadInbox() end
    else
        if event == "COMMODITY_PURCHASE_SUCCEEDED" and purchase then Add(purchase.itemID, purchase.quantity) end
        purchase = nil
    end
end)
