-- Juan's Addons: shared code.
-- The value calculation lives here so that every addon gives the same number.

local ADDON_NAME = ...

JuansAddons = {}
local JA = JuansAddons

JA.AUCTION_CUT = 0.05 -- auction house cut taken from the sale price

local POOR_QUALITY = 0
local BAG_FRAMES = { "ContainerFrameCombinedBags", "ContainerFrame1" }
local ADDONS = {
    "MejorValorBolsa", "MenosValor", "MoverTodo", "CorreoConHueco", "CalculadoraCompra", "DondeVender",
    "HistorialMateriales",
}
local OTHER_BAG_ADDONS = { "Baganator", "Bagnon", "BetterBags", "AdiBags", "ArkInventory", "VoidBags" }

function JA.Print(text)
    print("|cffffd100Juan's Addons:|r " .. text)
end

function JA.FormatMoney(copper)
    return GetMoneyString(math.floor(copper), true)
end

-- Renames keys of a saved table: { [old] = new }. Data saved up to 3.6.0 used
-- Spanish keys.
function JA.RenameKeys(tbl, names)
    for old, new in pairs(names) do
        if tbl[old] ~= nil then
            if tbl[new] == nil then tbl[new] = tbl[old] end
            tbl[old] = nil
        end
    end
end

-- ----------------------------------------------------------------------------
-- VALUE
-- ----------------------------------------------------------------------------

-- Auctionator's API, or nil if it is not installed.
function JA.Auctionator()
    return Auctionator and Auctionator.API and Auctionator.API.v1
end

-- Unit price in Auctionator, or 0 if it has none.
function JA.AuctionPrice(link, itemID)
    local api = JA.Auctionator()
    if not api then return 0 end
    local ok, price
    if link and not (issecretvalue and issecretvalue(link)) then
        ok, price = pcall(api.GetAuctionPriceByItemLink, ADDON_NAME, link)
    else
        ok, price = pcall(api.GetAuctionPriceByItemID, ADDON_NAME, itemID)
    end
    return ok and type(price) == "number" and price or 0
end

function JA.AfterCut(gross)
    return gross - math.ceil(gross * JA.AUCTION_CUT)
end

-- The most you can get for one unit: the vendor or the auction after the cut.
-- The second value tells whether Auctionator has a price. nil if the game has not
-- loaded the item yet.
function JA.UnitValue(itemID, link)
    local vendor = select(11, C_Item.GetItemInfo(itemID))
    if not vendor then
        C_Item.RequestLoadItemDataByID(itemID)
        return nil
    end
    local auction = JA.AuctionPrice(link, itemID)
    return math.max(vendor, auction * (1 - JA.AUCTION_CUT)), auction > 0
end

local function RawValue(info)
    local quantity = info.stackCount or 1
    local vendor = select(11, C_Item.GetItemInfo(info.itemID))
    if not vendor then
        C_Item.RequestLoadItemDataByID(info.itemID)
        return nil
    end
    local best = vendor * quantity
    if not info.isBound and info.quality ~= POOR_QUALITY then
        best = math.max(best, JA.AfterCut(JA.AuctionPrice(info.hyperlink, info.itemID) * quantity))
    end
    return best
end

-- Value of a stack. Soulbound and grey items use the vendor price, and materials
-- with a conversion (Conversions.lua) are worth what is crafted with them.
-- The second value, only with a conversion, is what it would be worth raw.
-- Returns nil if the game has not loaded some item yet.
function JA.StackValue(info)
    local raw = RawValue(info)
    if not raw then return nil end
    local conversion = not info.isBound and JA.Conversion(info.itemID)
    if not conversion then return raw end

    local unit, hasPrice = JA.UnitValue(conversion.result)
    if not unit then return nil end
    local crafted = unit * (info.stackCount or 1) * conversion.makes / conversion.uses
    -- Without an auction price for the result there is no comparison: use the higher.
    if not hasPrice and crafted < raw then return raw end
    return crafted, raw
end

-- ----------------------------------------------------------------------------
-- BAG WINDOWS
-- ----------------------------------------------------------------------------

-- Blizzard's bag windows and the money strip of each one:
-- { { window = frame, money = frame }, ... }. Empty if another bag addon is used.
function JA.BagWindows()
    local list = {}
    for _, name in ipairs(OTHER_BAG_ADDONS) do
        if C_AddOns.IsAddOnLoaded(name) then return list end
    end
    for _, name in ipairs(BAG_FRAMES) do
        local window = _G[name]
        local money = window and (_G[name .. "MoneyFrame"] or window.MoneyFrame)
        if money then list[#list + 1] = { window = window, money = money } end
    end
    return list
end

-- ----------------------------------------------------------------------------
-- VERSION: a login message that shows what is loaded
-- ----------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    local version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "?"
    local loaded = {}
    for _, addon in ipairs(ADDONS) do
        if C_AddOns.IsAddOnLoaded(addon) then
            loaded[#loaded + 1] = C_AddOns.GetAddOnMetadata(addon, "Title")
        end
    end
    JA.Print(version .. (#loaded > 0 and " (" .. table.concat(loaded, ", ") .. ")" or ""))
end)
