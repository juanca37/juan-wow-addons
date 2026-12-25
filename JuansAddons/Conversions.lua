-- Conversions: what you craft with each material.
-- Cloth you are going to turn into bandages is worth what the bandages are worth.
-- Recipes are learned automatically when the profession window opens. They start
-- disabled, and the Recipes tab turns them on. With several enabled for the same
-- material, the one that pays the most counts.
--
-- JuansAddonsDB = {
--   known   = { [result] = { makes = 2, reagents = { [material] = 1, ... }, spell = id } },
--   enabled = { [result] = true or false },
--   vendorPrices = { [itemID] = unit price of what vendors always have in stock },
-- }

local JA = JuansAddons

-- Recipes that are there from the start.
local function Smelt(ore, spell)
    return { makes = 1, reagents = { [ore] = 1 }, spell = spell, enabled = true }
end
local BUILT_IN = {
    [2840] = Smelt(2770, 2657),    -- copper
    [3576] = Smelt(2771, 3304),    -- tin
    [2842] = Smelt(2775, 2658),    -- silver
    [3575] = Smelt(2772, 3307),    -- iron
    [3577] = Smelt(2776, 3308),    -- gold
    [3860] = Smelt(3858, 10097),   -- mithril
    [6037] = Smelt(7911, 10098),   -- truesilver
    [12359] = Smelt(10620, 16153), -- thorium
    [8544] = { makes = 1, reagents = { [4338] = 1 }, spell = 10840, enabled = true }, -- mageweave bandage
    [8545] = { makes = 1, reagents = { [4338] = 2 }, spell = 10841 }, -- heavy mageweave bandage
}

local TRADE_GOODS = Enum.ItemClass and Enum.ItemClass.Tradegoods or 7

local listeners, learnedListeners = {}, {}
local usedIn -- [material] = { result, ... }; rebuilt when a recipe is learned

-- Data saved up to 3.6.0: { recipes = { [material] = { [result] = { uses, makes } } },
-- chosen = { [material] = result or false } }, with Spanish keys.
local function Migrate(db)
    JA.RenameKeys(db, { recetas = "recipes", elegidas = "chosen" })
    db.known, db.enabled = db.known or {}, db.enabled or {}
    for material, results in pairs(db.recipes or {}) do
        for result, recipe in pairs(results) do
            JA.RenameKeys(recipe, { gasta = "uses", saca = "makes" })
            db.known[result] = db.known[result] or { makes = recipe.makes, reagents = { [material] = recipe.uses } }
        end
    end
    for material, chosen in pairs(db.chosen or {}) do
        for _, recipes in ipairs({ BUILT_IN, db.known }) do
            for result, recipe in pairs(recipes) do
                if recipe.reagents[material] then db.enabled[result] = result == chosen end
            end
        end
    end
    db.recipes, db.chosen = nil, nil
end

local function DB()
    JuansAddonsDB = JuansAddonsDB or {}
    local db = JuansAddonsDB
    if db.recetas or db.elegidas or db.recipes or db.chosen then Migrate(db) end
    db.known, db.enabled, db.vendorPrices = db.known or {}, db.enabled or {}, db.vendorPrices or {}
    return db
end

local function Notify()
    for _, func in ipairs(listeners) do func() end
end

-- Calls `func` when the value of the materials changes because of the recipes.
function JA.OnConversionsChanged(func)
    listeners[#listeners + 1] = func
end

-- Calls `func` when new recipes are learned.
function JA.OnRecipesLearned(func)
    learnedListeners[#learnedListeners + 1] = func
end

-- ----------------------------------------------------------------------------
-- RECIPES
-- ----------------------------------------------------------------------------

-- { makes, reagents } of a result, or nil. What the game says beats the built in.
function JA.Recipe(result)
    return DB().known[result] or BUILT_IN[result]
end

-- Seconds each craft takes, or nil if the game does not say.
function JA.CraftSeconds(result)
    local recipe = JA.Recipe(result)
    local spell = recipe and (recipe.spell or BUILT_IN[result] and BUILT_IN[result].spell)
    local info = spell and C_Spell.GetSpellInfo(spell)
    if info and info.castTime and info.castTime > 0 then return info.castTime / 1000 end
end

function JA.IsRecipeEnabled(result)
    local enabled = DB().enabled[result]
    if enabled == nil then enabled = BUILT_IN[result] and BUILT_IN[result].enabled end
    return enabled or false
end

function JA.SetRecipeEnabled(result, enabled)
    DB().enabled[result] = enabled and true or false
    Notify()
end

local function UsedIn()
    if usedIn then return usedIn end
    usedIn = {}
    local seen = {}
    for _, recipes in ipairs({ DB().known, BUILT_IN }) do
        for result in pairs(recipes) do
            if not seen[result] then
                seen[result] = true
                for material in pairs(JA.Recipe(result).reagents) do
                    usedIn[material] = usedIn[material] or {}
                    table.insert(usedIn[material], result)
                end
            end
        end
    end
    return usedIn
end

-- What a vendor charges for one unit, or nil. These reagents (coal, thread...) are
-- not materials: they are bought when needed and only take their price away.
function JA.VendorPrice(itemID)
    return DB().vendorPrices[itemID]
end

function JA.IsMaterial(itemID)
    return UsedIn()[itemID] ~= nil and not JA.VendorPrice(itemID)
end

-- Every material used by some recipe.
function JA.Materials()
    local list = {}
    for material in pairs(UsedIn()) do
        if JA.IsMaterial(material) then list[#list + 1] = material end
    end
    return list
end

-- Everything some recipe makes.
function JA.Results()
    local list = {}
    for result in pairs(BUILT_IN) do list[#list + 1] = result end
    for result in pairs(DB().known) do
        if not BUILT_IN[result] then list[#list + 1] = result end
    end
    return list
end

-- ----------------------------------------------------------------------------
-- OPTIONS OF A MATERIAL
-- ----------------------------------------------------------------------------

-- While JA.Cached runs, prices and values are worked out only once per item.
local cache

function JA.Cached(func)
    if cache then return func() end
    cache = { units = {}, materials = {} }
    local ok, result = pcall(func)
    cache = nil
    if not ok then error(result, 0) end
    return result
end

-- JA.UnitValue: the value and whether it has an auction price.
local function UnitValue(itemID)
    if not cache then return JA.UnitValue(itemID) end
    local known = cache.units[itemID]
    if not known then
        known = { JA.UnitValue(itemID) }
        cache.units[itemID] = known
    end
    return known[1], known[2]
end

-- The other reagents of a recipe, per craft: { { itemID, count }, ... }, and whether
-- vendors sell all of them.
local function Others(recipe, material)
    local others, single = {}, true
    for itemID, count in pairs(recipe.reagents) do
        if itemID ~= material then
            others[#others + 1] = { itemID = itemID, count = count }
            single = single and JA.VendorPrice(itemID) ~= nil
        end
    end
    table.sort(others, function(a, b) return a.itemID < b.itemID end)
    return others, single
end

-- Everything a material can be made into, directly or through what is made from it
-- (tin ore > tin bar > bronze): { { result, uses, makes, others, single, via }, ... }
-- via: { result, crafts } of the step in between, per craft of the result.
local function Entries(material)
    local entries, seen = {}, { [material] = true }
    for _, result in ipairs(UsedIn()[material] or {}) do
        local recipe = JA.Recipe(result)
        local others, single = Others(recipe, material)
        entries[#entries + 1] = { result = result, uses = recipe.reagents[material], makes = recipe.makes,
            others = others, single = single }
        seen[result] = true
    end
    for i = 1, #entries do
        local first = entries[i]
        for _, result in ipairs(first.single and UsedIn()[first.result] or {}) do
            local recipe = JA.Recipe(result)
            if not seen[result] and not recipe.reagents[material] then
                seen[result] = true
                local others, single = Others(recipe, first.result)
                local batches = recipe.reagents[first.result] / first.makes
                for _, other in ipairs(first.others) do
                    others[#others + 1] = { itemID = other.itemID, count = other.count * batches }
                end
                entries[#entries + 1] = { result = result, uses = first.uses * batches, makes = recipe.makes,
                    others = others, single = single,
                    via = { result = first.result, crafts = batches } }
            end
        end
    end
    return entries
end

-- What one unit of the material gets with an entry, given what the other reagents
-- cost, and whether the result has an auction price. nil if something has not loaded.
local function EntryValue(entry, othersCost)
    local unit, hasPrice = UnitValue(entry.result)
    if not unit or not othersCost then return nil end
    return (unit * entry.makes - othersCost) / entry.uses, hasPrice
end

-- Adds up the other reagents, asking `price(itemID)` for what vendors do not sell.
local function OthersCost(entry, price)
    local cost = 0
    for _, other in ipairs(entry.others) do
        local unit = JA.VendorPrice(other.itemID) or price(other.itemID)
        if not unit then return nil end
        cost = cost + unit * other.count
    end
    return cost
end

-- What one unit is worth on its own: raw, or crafted with the best enabled recipe
-- that needs no other material. The second value, only if crafted, is the raw one.
-- nil if the game has not loaded something yet.
local function MaterialValue(material, link)
    local raw
    if link then raw = JA.UnitValue(material, link) else raw = UnitValue(material) end
    if not raw then return nil end
    local best
    for _, entry in ipairs(Entries(material)) do
        if entry.single and JA.IsRecipeEnabled(entry.result) then
            local value, hasPrice = EntryValue(entry, OthersCost(entry, UnitValue))
            if not value then return nil end
            -- Without an auction price for the result there is no comparison: use the higher.
            if hasPrice or value >= raw then best = math.max(best or value, value) end
        end
    end
    if best then return best, raw end
    return raw
end

function JA.MaterialValue(material, link)
    if not cache or link then return MaterialValue(material, link) end
    local known = cache.materials[material]
    if not known then
        known = { MaterialValue(material) }
        cache.materials[material] = known
    end
    return known[1], known[2]
end

-- Everything a material can be made into, best first. The entries above, plus:
-- enabled; value: what one unit of the material gets that way, once the other
-- materials take what they are worth (nil if something has not loaded yet); hasPrice.
function JA.Options(material)
    local options = Entries(material)
    for _, option in ipairs(options) do
        option.enabled = JA.IsRecipeEnabled(option.result)
        option.value, option.hasPrice = EntryValue(option, OthersCost(option, JA.MaterialValue))
    end
    table.sort(options, function(a, b)
        local x, y = a.value or -math.huge, b.value or -math.huge
        if x ~= y then return x > y end
        return a.result < b.result
    end)
    return options
end

-- The enabled option that pays the most, or nil if the material is sold raw.
function JA.Conversion(material)
    if not UsedIn()[material] then return nil end
    for _, option in ipairs(JA.Options(material)) do
        if option.enabled then return option end
    end
end

-- What buying the other reagents of an option costs, per craft. nil if something has
-- not loaded yet.
-- With `strict`, also nil if one of them has no price to buy it at.
function JA.OthersPrice(option, strict)
    return OthersCost(option, function(itemID)
        local price = JA.AuctionPrice(nil, itemID)
        if price > 0 then return price end
        return not strict and UnitValue(itemID) or nil
    end)
end

-- Seconds one craft of an option takes, including the step in between. nil if the game
-- does not say.
function JA.OptionSeconds(option)
    local seconds = JA.CraftSeconds(option.result)
    if not seconds or not option.via then return seconds end
    local before = JA.CraftSeconds(option.via.result)
    return before and seconds + before * option.via.crafts
end

-- "1 Lingote de cobre y 1 Carbón", or how many materials when there are too many.
function JA.OthersText(option)
    if #option.others > 3 then return ("otros %d materiales"):format(#option.others) end
    return JA.ReagentsText(option.others)
end

-- { { itemID, count }, ... } as "1 Lingote de cobre y 1 Carbón".
function JA.ReagentsText(reagents)
    local names = {}
    for i, reagent in ipairs(reagents) do names[i] = ("%g %s"):format(reagent.count, JA.ItemName(reagent.itemID)) end
    if #names > 1 then names[#names - 1] = names[#names - 1] .. " y " .. table.remove(names) end
    return table.concat(names, ", ")
end

-- ----------------------------------------------------------------------------
-- RECIPES THAT TAKE SEVERAL MATERIALS
-- ----------------------------------------------------------------------------

-- The only material of a recipe and how many each result uses, or nil.
local function OnlyMaterial(result)
    local recipe = JA.Recipe(result)
    if not recipe then return nil end
    local material
    for itemID in pairs(recipe.reagents) do
        if not JA.VendorPrice(itemID) then
            if material then return nil end
            material = itemID
        end
    end
    if material then return material, recipe.reagents[material] / recipe.makes end
end

-- What `crafts` of a recipe take from `have`: { [itemID] = units }. The reagent
-- itself goes first, then what it is made from (ore for a bar). nil if not enough.
local function Take(recipe, crafts, have)
    local taken = {}
    for reagent, count in pairs(recipe.reagents) do
        if not JA.VendorPrice(reagent) then
            local needed = count * crafts
            local direct = math.min(needed, (have[reagent] or 0) - (taken[reagent] or 0))
            if direct > 0 then
                taken[reagent] = (taken[reagent] or 0) + direct
                needed = needed - direct
            end
            if needed > 0 then
                local source, uses = OnlyMaterial(reagent)
                if not source then return nil end
                taken[source] = (taken[source] or 0) + needed * uses
                if taken[source] > (have[source] or 0) then return nil end
            end
        end
    end
    return taken
end

-- As many crafts as `have` allows: { result, count, value, gain, taken }, or nil if
-- it is not possible or the materials are worth more on their own. The second value
-- is true if the game has not loaded something yet.
local function BestBatch(result, have)
    local recipe = JA.Recipe(result)
    local low, high = 0, math.huge
    for reagent, count in pairs(recipe.reagents) do
        if not JA.VendorPrice(reagent) then
            local source, uses = OnlyMaterial(reagent)
            local available = (have[reagent] or 0) + (source and (have[source] or 0) / uses or 0)
            high = math.min(high, math.floor(available / count))
        end
    end
    if high == math.huge then return nil end -- everything comes from vendors
    -- Two reagents can come from the same material, so look for the real limit.
    while low < high do
        local middle = math.ceil((low + high) / 2)
        if Take(recipe, middle, have) then low = middle else high = middle - 1 end
    end
    if low == 0 then return nil end
    local unit = UnitValue(result)
    if not unit then return nil, true end
    local taken, cost = Take(recipe, low, have), 0
    for itemID, units in pairs(taken) do
        local worth = JA.MaterialValue(itemID)
        if not worth then return nil, true end
        cost = cost + worth * units
    end
    for reagent, count in pairs(recipe.reagents) do
        cost = cost + (JA.VendorPrice(reagent) or 0) * count * low
    end
    local value = unit * recipe.makes * low
    if value <= cost then return nil end
    return { result = result, count = recipe.makes * low, value = value, gain = value - cost, taken = taken }
end

-- Shares `have` ({ [itemID] = units }) among the enabled recipes that take several
-- materials, without using anything twice. The batch that gains the most goes first.
-- Returns the batches and whether something has not loaded yet.
function JA.Combine(have)
    local recipes, batches, missing = {}, {}, false
    for _, result in ipairs(JA.Results()) do
        if JA.IsRecipeEnabled(result) and not OnlyMaterial(result) then recipes[#recipes + 1] = result end
    end
    while true do
        local best
        for _, result in ipairs(recipes) do
            local batch, notLoaded = BestBatch(result, have)
            missing = missing or notLoaded or false
            if batch and (not best or batch.gain > best.gain) then best = batch end
        end
        if not best then return batches, missing end
        for itemID, units in pairs(best.taken) do have[itemID] = have[itemID] - units end
        batches[#batches + 1] = best
    end
end

local MIN_GAIN = 100 -- one silver: for less than that it is not worth a trip

-- What you would have to buy to make as many of `result` as the materials you do
-- have allow: { result, count, missing = { { itemID, count }, ... }, gain }. nil if
-- you lack more materials than you have, or it would not pay off.
local function MissingFor(result, have)
    local recipe = JA.Recipe(result)
    local available, held, lacking, crafts = {}, 0, 0, math.huge
    for reagent, count in pairs(recipe.reagents) do
        if not JA.VendorPrice(reagent) then
            local source, uses = OnlyMaterial(reagent)
            available[reagent] = (have[reagent] or 0) + (source and math.floor((have[source] or 0) / uses) or 0)
            if available[reagent] >= count then
                held = held + 1
                crafts = math.min(crafts, math.floor(available[reagent] / count))
            else
                lacking = lacking + 1
            end
        end
    end
    if held == 0 or lacking == 0 or lacking > held then return nil end

    local missing, cost, after = {}, 0, {}
    for itemID, units in pairs(have) do after[itemID] = units end
    for reagent, count in pairs(recipe.reagents) do
        local units = count * crafts - (available[reagent] or 0)
        if JA.VendorPrice(reagent) then
            cost = cost + JA.VendorPrice(reagent) * count * crafts
        elseif units > 0 then
            local price = JA.AuctionPrice(nil, reagent)
            if price <= 0 then return nil end
            missing[#missing + 1] = { itemID = reagent, count = units }
            cost = cost + price * units
            after[reagent] = (after[reagent] or 0) + units
        end
    end
    local unit, taken = UnitValue(result), Take(recipe, crafts, after)
    if not unit or not taken then return nil end
    -- What you already have could be sold instead; what you buy is paid above.
    for _, item in ipairs(missing) do taken[item.itemID] = taken[item.itemID] - item.count end
    for itemID, units in pairs(taken) do
        local worth = JA.MaterialValue(itemID)
        if not worth then return nil end
        cost = cost + worth * units
    end
    local gain = unit * recipe.makes * crafts - cost
    if gain < MIN_GAIN then return nil end
    table.sort(missing, function(a, b) return a.itemID < b.itemID end)
    return { result = result, count = recipe.makes * crafts, missing = missing, gain = gain }
end

-- Enabled recipes that only need a few more materials, the most profitable first.
function JA.AlmostReady(have)
    local list = {}
    for _, result in ipairs(JA.Results()) do
        if JA.IsRecipeEnabled(result) and not OnlyMaterial(result) then list[#list + 1] = MissingFor(result, have) end
    end
    table.sort(list, function(a, b)
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.result < b.result
    end)
    return list
end

-- ----------------------------------------------------------------------------
-- LEARNING RECIPES FROM THE PROFESSION WINDOW
-- ----------------------------------------------------------------------------

-- The result and the recipe, if you know it.
local function ReadRecipe(id)
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    if not info or not info.learned then return end
    local recipe = C_TradeSkillUI.GetRecipeSchematic(id, false)
    if not recipe or not recipe.outputItemID then return end
    local reagents = {}
    for _, slot in ipairs(recipe.reagentSlotSchematics) do
        if slot.required then
            local reagent = slot.reagents[1]
            if #slot.reagents ~= 1 or not reagent.itemID or slot.quantityRequired <= 0 then return end
            reagents[reagent.itemID] = (reagents[reagent.itemID] or 0) + slot.quantityRequired
        end
    end
    if not next(reagents) or reagents[recipe.outputItemID] then return end
    return recipe.outputItemID, { makes = math.max(recipe.quantityMin or 1, 1), reagents = reagents, spell = id }
end

local function BelongsToSomeoneElse()
    for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
        local func = C_TradeSkillUI[name]
        if func and func() then return true end
    end
    return false
end

local function LearnRecipes()
    if BelongsToSomeoneElse() then return end
    local known = DB().known
    for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
        local ok, result, recipe = pcall(ReadRecipe, id)
        if ok and result then known[result] = recipe end
    end
    usedIn = nil
    for _, func in ipairs(learnedListeners) do func() end
    JA.RefreshTab("recipes")
end

-- ----------------------------------------------------------------------------
-- LEARNING WHAT VENDORS SELL
-- ----------------------------------------------------------------------------

local function MerchantItem(index)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(index)
        if info then return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost end
        return
    end
    local _, _, price, stackCount, numAvailable, _, _, hasExtendedCost = GetMerchantItemInfo(index)
    return price, stackCount, numAvailable, hasExtendedCost
end

local function LearnVendorPrices()
    local prices, changed = DB().vendorPrices, false
    for index = 1, GetMerchantNumItems() do
        local link = GetMerchantItemLink(index)
        local itemID = link and C_Item.GetItemInfoInstant(link)
        local price, stackCount, numAvailable, hasExtendedCost = MerchantItem(index)
        if itemID and price and price > 0 and numAvailable == -1 and not hasExtendedCost
            and select(6, C_Item.GetItemInfoInstant(itemID)) == TRADE_GOODS then
            local unit = price / math.max(stackCount or 1, 1)
            changed = changed or prices[itemID] ~= unit
            prices[itemID] = unit
        end
    end
    if changed then Notify() end
end

local pending = false
local events = CreateFrame("Frame")
events:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
events:RegisterEvent("MERCHANT_SHOW")
events:SetScript("OnEvent", function(_, event)
    if event == "MERCHANT_SHOW" then
        LearnVendorPrices()
        return
    end
    if pending then return end
    pending = true
    C_Timer.After(1, function()
        pending = false
        LearnRecipes()
    end)
end)
