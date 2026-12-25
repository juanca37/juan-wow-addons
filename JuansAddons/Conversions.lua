-- Conversions: what you craft with each material.
-- Cloth you are going to turn into bandages is worth what the bandages are worth.
-- Recipes are learned automatically when the profession window opens. They start
-- disabled, and the Recipes tab turns them on. With several enabled for the same
-- material, the one that pays the most counts.
--
-- JuansAddonsDB = {
--   known   = { [result] = { makes = 1, reagents = { [material] = 2 } } },
--   enabled = { [result] = true or false },
-- }

local JA = JuansAddons

-- Recipes that are there from the start.
local function Smelt(ore)
    return { makes = 1, reagents = { [ore] = 1 }, enabled = true }
end
local BUILT_IN = {
    [2840] = Smelt(2770),   -- copper
    [3576] = Smelt(2771),   -- tin
    [2842] = Smelt(2775),   -- silver
    [3575] = Smelt(2772),   -- iron
    [3577] = Smelt(2776),   -- gold
    [3860] = Smelt(3858),   -- mithril
    [6037] = Smelt(7911),   -- truesilver
    [12359] = Smelt(10620), -- thorium
    [8544] = { makes = 1, reagents = { [4338] = 1 }, enabled = true }, -- mageweave bandage
    [8545] = { makes = 1, reagents = { [4338] = 2 } },                 -- heavy mageweave bandage
}

local listeners = {}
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
    db.known, db.enabled = db.known or {}, db.enabled or {}
    return db
end

local function Notify()
    for _, func in ipairs(listeners) do func() end
end

-- Calls `func` when the value of the materials changes because of the recipes.
function JA.OnConversionsChanged(func)
    listeners[#listeners + 1] = func
end

-- ----------------------------------------------------------------------------
-- RECIPES
-- ----------------------------------------------------------------------------

-- { makes, reagents } of a result, or nil. What the game says beats the built in.
function JA.Recipe(result)
    return DB().known[result] or BUILT_IN[result]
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

-- Every item used by some recipe.
function JA.Materials()
    local list = {}
    for material in pairs(UsedIn()) do list[#list + 1] = material end
    return list
end

function JA.IsMaterial(itemID)
    return UsedIn()[itemID] ~= nil
end

-- ----------------------------------------------------------------------------
-- OPTIONS OF A MATERIAL
-- ----------------------------------------------------------------------------

-- Everything a material can be made into, best first:
-- { { result, uses, makes, enabled, value, hasPrice }, ... }
-- value: what one unit of the material gets that way; nil if the game has not
-- loaded the result yet. hasPrice: whether the result has an auction price.
function JA.Options(material)
    local options = {}
    for _, result in ipairs(UsedIn()[material] or {}) do
        local recipe = JA.Recipe(result)
        local option = { result = result, uses = recipe.reagents[material], makes = recipe.makes,
            enabled = JA.IsRecipeEnabled(result) }
        local unit, hasPrice = JA.UnitValue(result)
        if unit then option.value, option.hasPrice = unit * option.makes / option.uses, hasPrice end
        options[#options + 1] = option
    end
    table.sort(options, function(a, b)
        local x, y = a.value or -1, b.value or -1
        if x ~= y then return x > y end
        return a.result < b.result
    end)
    return options
end

-- The enabled option that pays the most, or nil if the material is sold raw.
function JA.Conversion(material)
    for _, option in ipairs(JA.Options(material)) do
        if option.enabled then return option end
    end
end

-- ----------------------------------------------------------------------------
-- LEARNING RECIPES FROM THE PROFESSION WINDOW
-- ----------------------------------------------------------------------------

-- The result and the recipe, if it is known and takes a single material.
local function ReadRecipe(id)
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    if not info or not info.learned then return end
    local recipe = C_TradeSkillUI.GetRecipeSchematic(id, false)
    if not recipe or not recipe.outputItemID then return end
    local reagents, count = {}, 0
    for _, slot in ipairs(recipe.reagentSlotSchematics) do
        if slot.required then
            local reagent = slot.reagents[1]
            if #slot.reagents ~= 1 or not reagent.itemID or slot.quantityRequired <= 0 then return end
            reagents[reagent.itemID] = slot.quantityRequired
            count = count + 1
        end
    end
    if count ~= 1 or reagents[recipe.outputItemID] then return end
    return recipe.outputItemID, { makes = math.max(recipe.quantityMin or 1, 1), reagents = reagents }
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
    JA.RefreshTab("recipes")
end

local pending = false
local events = CreateFrame("Frame")
events:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
events:SetScript("OnEvent", function()
    if pending then return end
    pending = true
    C_Timer.After(1, function()
        pending = false
        LearnRecipes()
    end)
end)
