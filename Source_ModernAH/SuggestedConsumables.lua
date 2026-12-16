if not Auctionator.Constants.IsForever or GetLocale() ~= "enUS" then
  return
end

local foodAndDrink = 5
local bandage = 7
local potion = 1
local elixir = 2
local firstAidSkillLine = 129
local foreverFirstAidSkillLine = 2942
local categories = {
  [potion] = "Potions",
  [elixir] = "Elixirs",
  [3] = "Flasks",
  [bandage] = "Bandages",
}

local currentScan
local foodAndDrinkDetails = {}
local potionAndElixirDetails = {}

local statPatterns = {
  { "HP5", "health%s+every%s+5%s+sec", "health%s+per%s+5%s+sec" },
  { "MP5", "mana%s+every%s+5%s+sec", "mana%s+per%s+5%s+sec" },
  { "Armor Penetration", "armor penetration" },
  { "Armor", "armor" },
  { "Strength", "strength" },
  { "Agility", "agility" },
  { "Stamina", "stamina" },
  { "Intellect", "intellect" },
  { "Spirit", "spirit" },
  { "Fishing", "fishing skill", "fishing" },
  { "Health", "maximum health", "max health", "health%s+by" },
  { "Mana", "maximum mana", "max mana", "mana%s+by" },
  { "Attack Power", "attack power" },
  { "Arcane Damage", "arcane damage", "arcane spell damage", "damage done by arcane spells" },
  { "Fire Damage", "fire damage", "fire spell damage", "damage done by fire spells" },
  { "Frost Damage", "frost damage", "frost spell damage", "damage done by frost spells" },
  { "Holy Damage", "holy damage", "holy spell damage", "damage done by holy spells" },
  { "Nature Damage", "nature damage", "nature spell damage", "damage done by nature spells" },
  { "Shadow Damage", "shadow damage", "shadow spell damage", "damage done by shadow spells" },
  { "Spell Power", "spell power", "spell damage", "damage done by spells" },
  { "Healing", "healing done by spells and effects", "healing done by spells", "spell healing", "healing power", "bonus healing" },
  { "Damage", "physical damage", "weapon damage", "damage" },
  { "Critical Strike", "critical strike", "critical hit" },
  { "Hit", "hit rating", "chance to hit" },
  { "Haste", "haste" },
  { "Defense", "defense" },
  { "Dodge", "dodge" },
  { "Resistance", "resistance to all schools of magic", "resistance" },
  { "Movement Speed", "movement speed", "run speed", "running speed" },
  { "Damage Absorption", "damage absorbed" },
}

local function TooltipLineText(line)
  return (line.leftText or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end

local function RestoredAmount(effect, resource, otherResource)
  local resourceWord = resource .. "%f[%A]"
  if effect:match(resource .. "%s+per%f[%A]") or effect:match(resource .. "%s+every%f[%A]")
      or effect:match(resource .. "%s+each%f[%A]") then
    return
  end

  local amount = effect:match("^(%d[%d,]*)%s+" .. resourceWord)
    or effect:match("^%d[%d,]*%s+" .. otherResource .. "%s+and%s+(%d[%d,]*)%s+" .. resourceWord)
    or effect:match("^(%d[%d,]*)%s+" .. otherResource .. "%s+and%s+" .. resourceWord)
  if amount then
    return tonumber((amount:gsub(",", "")))
  end
end

local ParseConsumableEffect

local function FoodOrDrink(itemID)
  local cached = foodAndDrinkDetails[itemID]
  if cached then
    return cached.category, cached.value, cached.stat, cached.statValue
  end

  -- The client uses one subclass for both foods and drinks.
  local tooltip = C_TooltipInfo.GetItemByID(itemID)
  if not tooltip or not tooltip.lines or #tooltip.lines == 0 then
    return
  end

  local restoresMana, restoresHealth, drink = false, false, false
  local health, mana, stat, statValue
  for _, line in ipairs(tooltip.lines) do
    local text = TooltipLineText(line):lower():gsub("%s+", " ")
    if text:match("^%s*use:") then
      restoresMana = restoresMana or text:find("restores?[^%.]*%f[%a]mana%f[%A]") ~= nil
      restoresHealth = restoresHealth or text:find("restores?[^%.]*%f[%a]health%f[%A]") ~= nil
      drink = drink or text:find("drink", 1, true) ~= nil
        or text:find("alcohol", 1, true) ~= nil or text:find("intoxicat", 1, true) ~= nil

      for effect in text:gmatch("restores?%s+([^%.]+)") do
        health = health or RestoredAmount(effect, "health", "mana")
        mana = mana or RestoredAmount(effect, "mana", "health")
      end

      local buff = text:match("well fed%s+(.+)") or text:match("(%f[%a]gains?%s+%d.+)")
      if buff and not stat then
        stat, statValue = ParseConsumableEffect(buff)
      end
    end
  end

  local category = "Foods"
  local value = health or 0
  if drink or (restoresMana and not restoresHealth) then
    category = "Drinks"
    value = mana or 0
    stat, statValue = nil, nil
  end
  foodAndDrinkDetails[itemID] = { category = category, value = value, stat = stat, statValue = statValue }
  return category, value, stat, statValue
end

local function BandageHealing(itemID)
  local tooltip = C_TooltipInfo.GetItemByID(itemID)
  if not tooltip or not tooltip.lines or #tooltip.lines == 0 then
    return
  end

  for _, line in ipairs(tooltip.lines) do
    local text = TooltipLineText(line):lower():gsub("%s+", " ")
    local effect = text:match("^%s*use:%s*(.+)") or text
    local amount = effect:match("^(%d[%d,]*)%s+health%s+over%f[%A]")
      or effect:match("^heals?%s+(%d[%d,]*)%s+damage%f[%A]")
      or effect:match("^heals?%s+(%d[%d,]*)%s+health%f[%A]")
      or effect:match("^restores?%s+(%d[%d,]*)%s+health%f[%A]")
    if amount then
      return tonumber((amount:gsub(",", "")))
    end
  end
  return 0
end

function Auctionator.Shopping.GetRecoveryValue(itemID)
  if not itemID or itemID <= 0 then
    return 0
  end
  local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(itemID)
  if class ~= Enum.ItemClass.Consumable then
    return 0
  elseif subclass == bandage then
    return BandageHealing(itemID)
  elseif subclass ~= foodAndDrink then
    return 0
  end

  local _, value, stat, statValue = FoodOrDrink(itemID)
  return value, stat, statValue
end

ParseConsumableEffect = function(text)
  text = text:gsub("%s+", " ")
  local duration, unit = text:match("breathe water for (%d+)%s+(%a+)")
  if not duration then
    duration, unit = text:match("water breathing for (%d+)%s+(%a+)")
  end
  if duration then
    local minutes = tonumber(duration)
    if unit:match("^hour") then
      return "Waterbreathing", minutes * 60
    elseif unit:match("^sec") then
      return "Waterbreathing", minutes / 60
    elseif unit:match("^min") then
      return "Waterbreathing", minutes
    end
  end

  local firstStat, firstPosition, firstValue
  for _, stat in ipairs(statPatterns) do
    for index = 2, #stat do
      local position, ending = text:find("%f[%a]" .. stat[index] .. "%f[%A]")
      if position and (not firstPosition or position < firstPosition) then
        local beforeStat = text:sub(1, position - 1)
        local afterStat = text:sub(ending + 1)
        local amount = afterStat:match("^%s+by%s+(%d[%d,%.]*)")
          or afterStat:match("^%s+by up to%s+(%d[%d,%.]*)")
          or afterStat:match("^%s+goes up by%s+(%d[%d,%.]*)")
          or beforeStat:match("(%d[%d,%.]*)%s+$")
        if not amount and text:sub(position, ending):match(" by$") then
          amount = afterStat:match("^%s+(%d[%d,%.]*)")
        end
        local value = amount and tonumber((amount:gsub(",", ""):gsub("%.$", "")))
        if value then
          firstStat, firstPosition, firstValue = stat[1], position, value
        end
      end
    end
  end
  return firstStat, firstValue
end

local recoveryResources = { health = "Health", mana = "Mana", rage = "Rage" }
local recoveryVerbs = { "restores?", "gains?", "generates?", "grants?", "gives?", "heals? you for", "increases? rage by" }

local function ParsePotionEffect(text)
  text = text:gsub("%s+", " "):gsub("–", "-")
  for _, verb in ipairs(recoveryVerbs) do
    local amount = text:match("%f[%a]" .. verb .. "%s+(.+)")
    if amount then
      amount = amount:gsub("^up to%s+", ""):gsub("^an?%s+additional%s+", "")
      local low, high, ending = amount:match("^(%d[%d,]*)%s+to%s+(%d[%d,]*)()")
      if not low then
        low, high, ending = amount:match("^(%d[%d,]*)%s*%-%s*(%d[%d,]*)()")
      end
      if not low then
        low, ending = amount:match("^(%d[%d,]*)()")
      end
      local suffix = ending and amount:sub(ending)
      local resource = suffix and (suffix:match("^%s+points?%s+of%s+(%a+)") or suffix:match("^%s+(%a+)"))
      local stat = recoveryResources[resource]
      if verb == "increases? rage by" then
        stat = "Rage"
      elseif verb == "heals? you for" then
        stat = "Health"
      end
      if low and stat then
        local minimum = tonumber((low:gsub(",", "")))
        local maximum = high and tonumber((high:gsub(",", ""))) or minimum
        return stat, (minimum + maximum) / 2, "Potions"
      end
    end
  end

  local low, high, school = text:match("absorbs?%s+(%d[%d,]*)%s+to%s+(%d[%d,]*)%s+(%a+)%s+damage")
  if low then
    local minimum = tonumber((low:gsub(",", "")))
    local maximum = tonumber((high:gsub(",", "")))
    return school:gsub("^%l", string.upper) .. " Absorption", (minimum + maximum) / 2, "Burst"
  end

  local stat, value = ParseConsumableEffect(text)
  if stat then
    return stat, value, "Burst"
  end
end

function Auctionator.Shopping.GetPotionOrElixirStat(itemID)
  if not itemID or itemID <= 0 then
    return ""
  end
  local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(itemID)
  if class ~= Enum.ItemClass.Consumable or (subclass ~= elixir and subclass ~= potion) then
    return ""
  end
  local cached = potionAndElixirDetails[itemID]
  if cached then
    return cached.stat, cached.value, nil, cached.category
  end

  local parseEffect = subclass == potion and ParsePotionEffect or ParseConsumableEffect
  local tooltip = C_TooltipInfo.GetItemByID(itemID)
  for _, line in ipairs(tooltip and tooltip.lines or {}) do
    local stat, value, category = parseEffect(TooltipLineText(line):lower())
    if stat then
      potionAndElixirDetails[itemID] = { stat = stat, value = value, category = category }
      return stat, value, nil, category
    end
  end

  -- Some item-use text is supplied by the spell rather than the raw item tooltip.
  local _, spellID = C_Item.GetItemSpell(itemID)
  if spellID then
    local description = C_Spell.GetSpellDescription(spellID)
    if not description or description == "" then
      return nil, nil, spellID
    end
    local stat, value, category = parseEffect(description:lower())
    if stat then
      potionAndElixirDetails[itemID] = { stat = stat, value = value, category = category }
      return stat, value, nil, category
    end
  end

  if tooltip and tooltip.lines and #tooltip.lines > 0 then
    return ""
  end
end

local function BandageFirstAidRequirement(itemID)
  local tooltip = C_TooltipInfo.GetItemByID(itemID)
  if not tooltip or not tooltip.lines or #tooltip.lines == 0 then
    return
  end

  for _, line in ipairs(tooltip.lines) do
    local text = TooltipLineText(line)
    if text:match("^%s*Requires First Aid%f[%A]") then
      if text:match("^%s*Requires First Aid%s*$") then
        return 1
      end
      return tonumber(text:match("First Aid%s*%(%s*(%d+)%s*%)"))
    end
  end
  return 0
end

local function GetSkillRank(skillLine)
  local skill = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID and C_SkillInfo.GetSkillLineInfoByID(skillLine)
  local rank = skill and skill.rank
  if (issecretvalue and issecretvalue(rank)) or type(rank) ~= "number" then
    return 0
  end
  return rank
end

local QueueRefresh

local function GetSavedSuggestionItems()
  local state = Auctionator.SavedState
  local savedScans = state and state.SuggestedConsumablesByRealm
  return savedScans and savedScans[Auctionator.Variables.GetConnectedRealmRoot()]
end

local defaultSuggestedStats = {
  Foods = { "Agility", "Strength", "Stamina", "Intellect", "Fishing" },
  Elixirs = {
    "Agility", "Armor", "Damage", "Healing", "Health", "HP5", "Intellect",
    "MP5", "Spell Power", "Spirit", "Stamina", "Strength", "Waterbreathing",
  },
  Burst = {
    "Arcane Absorption", "Attack Power", "Fire Absorption", "Frost Absorption", "Healing",
    "Holy Absorption", "Movement Speed", "Nature Absorption", "Resistance", "Shadow Absorption", "Spell Power",
  },
}

local function RememberSuggestedStat(item)
  local state = Auctionator.SavedState
  local category = item and item.category
  local stat = item and item.stat
  if not state or not defaultSuggestedStats[category] or type(stat) ~= "string" or stat == "" then
    return
  end
  state.DiscoveredSuggestionStats = state.DiscoveredSuggestionStats or {}
  local discovered = state.DiscoveredSuggestionStats
  discovered[category] = discovered[category] or {}
  discovered[category][stat] = true
end

local seededSuggestedStats = false
local function RememberSavedSuggestedStats()
  local state = Auctionator.SavedState
  if seededSuggestedStats or not state then
    return
  end
  seededSuggestedStats = true
  for _, items in pairs(state.SuggestedConsumablesByRealm or {}) do
    for _, item in ipairs(items) do
      RememberSuggestedStat(item)
    end
  end
end

function Auctionator.Shopping.IsSuggestedStatEnabled(category, stat)
  local filters = AUCTIONATOR_SUGGESTION_FILTERS
  local categoryFilters = filters and filters[category:lower()]
  return not categoryFilters or categoryFilters[stat] ~= false
end

function Auctionator.Shopping.GetSuggestedStats(category)
  RememberSavedSuggestedStats()
  local stats = {}
  for _, stat in ipairs(defaultSuggestedStats[category]) do
    stats[stat] = true
  end
  local filters = AUCTIONATOR_SUGGESTION_FILTERS
  for stat in pairs(filters and filters[category:lower()] or {}) do
    stats[stat] = true
  end
  local state = Auctionator.SavedState
  local discovered = state and state.DiscoveredSuggestionStats
  for stat in pairs(discovered and discovered[category] or {}) do
    stats[stat] = true
  end
  for _, item in ipairs(currentScan and currentScan.items or GetSavedSuggestionItems() or {}) do
    if item.category == category and item.stat then
      stats[item.stat] = true
      RememberSuggestedStat(item)
    end
  end

  stats[""] = nil
  local ordered = {}
  for stat in pairs(stats) do
    table.insert(ordered, stat)
  end
  table.sort(ordered)
  if category == "Foods" then
    table.insert(ordered, "")
  end
  return ordered
end

local function GetSuggestedPotionOrElixirDetails(scan, item)
  if item.stat and (item.damageSchoolParsed or (item.stat ~= "Damage" and item.stat ~= "Spell Power")) then
    RememberSuggestedStat(item)
    return item.stat, item.value
  end

  local itemID = item.itemID
  if not itemID then
    local name = Auctionator.Search.SplitAdvancedSearch(item.term).searchString
    itemID = C_Item.GetItemInfoInstant(name)
    item.itemID = itemID
  end
  if not itemID then
    return
  end

  local stat, value, spellID, category = Auctionator.Shopping.GetPotionOrElixirStat(itemID)
  if stat and stat ~= "" then
    item.stat, item.value = stat, value
    item.damageSchoolParsed = true
    item.category = category or item.category
    RememberSuggestedStat(item)
    return stat, value
  end

  if stat == nil and scan.requestedElixirs and not scan.requestedElixirs[itemID] then
    scan.requestedElixirs[itemID] = true
    if spellID then
      Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(function()
        GetSuggestedPotionOrElixirDetails(scan, item)
        QueueRefresh(scan)
      end)
    else
      Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
        local _, _, pendingSpellID = Auctionator.Shopping.GetPotionOrElixirStat(itemID)
        if pendingSpellID then
          Spell:CreateFromSpellID(pendingSpellID):ContinueOnSpellLoad(function()
            GetSuggestedPotionOrElixirDetails(scan, item)
            QueueRefresh(scan)
          end)
        else
          GetSuggestedPotionOrElixirDetails(scan, item)
          QueueRefresh(scan)
        end
      end)
    end
  end
end

local inventory = Enum.InventoryType
local armor = Enum.ItemArmorSubclass
local armorClass, weaponClass = Enum.ItemClass.Armor, Enum.ItemClass.Weapon

local function GearFilter(classID, inventoryType, subclass)
  return { classID = classID, subClassID = subclass, inventoryType = inventoryType }
end

local function ArmorSlot(name, slot, ...)
  return { name = name, slots = { slot }, armorTypes = { ... } }
end

local gearSlots = {
  ArmorSlot("Head", INVSLOT_HEAD, inventory.IndexHeadType),
  { name = "Neck", slots = { INVSLOT_NECK }, filters = { GearFilter(armorClass, inventory.IndexNeckType, armor.Generic) } },
  ArmorSlot("Shoulders", INVSLOT_SHOULDER, inventory.IndexShoulderType),
  { name = "Back", slots = { INVSLOT_BACK }, filters = {
    GearFilter(armorClass, inventory.IndexCloakType, armor.Generic),
    GearFilter(armorClass, inventory.IndexCloakType, armor.Cloth),
  } },
  ArmorSlot("Chest", INVSLOT_CHEST, inventory.IndexChestType, inventory.IndexRobeType),
  ArmorSlot("Wrist", INVSLOT_WRIST, inventory.IndexWristType),
  ArmorSlot("Hands", INVSLOT_HAND, inventory.IndexHandType),
  ArmorSlot("Waist", INVSLOT_WAIST, inventory.IndexWaistType),
  ArmorSlot("Legs", INVSLOT_LEGS, inventory.IndexLegsType),
  ArmorSlot("Feet", INVSLOT_FEET, inventory.IndexFeetType),
  { name = "Finger", slots = { INVSLOT_FINGER1, INVSLOT_FINGER2 }, filters = {
    GearFilter(armorClass, inventory.IndexFingerType, armor.Generic),
  } },
  { name = "Trinket", slots = { INVSLOT_TRINKET1, INVSLOT_TRINKET2 }, filters = {
    GearFilter(armorClass, inventory.IndexTrinketType, armor.Generic),
  } },
  { name = "Main Hand", slots = { INVSLOT_MAINHAND }, filters = {
    GearFilter(weaponClass, inventory.IndexWeaponType),
    GearFilter(weaponClass, inventory.IndexWeaponmainhandType),
    GearFilter(weaponClass, inventory.Index2HweaponType),
  } },
  { name = "Off Hand", slots = { INVSLOT_OFFHAND }, filters = {
    GearFilter(weaponClass, inventory.IndexWeaponType),
    GearFilter(weaponClass, inventory.IndexWeaponoffhandType),
    GearFilter(armorClass, inventory.IndexShieldType, armor.Shield),
    GearFilter(armorClass, inventory.IndexHoldableType, armor.Generic),
  } },
  { name = "Ranged", slots = { INVSLOT_RANGED }, filters = {
    GearFilter(weaponClass, inventory.IndexRangedType),
    GearFilter(weaponClass, inventory.IndexRangedrightType),
    GearFilter(weaponClass, inventory.IndexThrownType),
    GearFilter(armorClass, inventory.IndexRelicType),
  } },
}

local gearByCategory = {}
for order, gear in ipairs(gearSlots) do
  gear.order = order
  gearByCategory["Gear" .. gear.name:gsub(" ", "")] = gear
end

local wandGear = {
  name = "Wands",
  slots = { INVSLOT_RANGED },
  filters = { GearFilter(weaponClass, nil, Enum.ItemWeaponSubclass.Wand) },
  order = gearByCategory.GearRanged.order,
}

function Auctionator.Shopping.GetGearSuggestion(category)
  local _, playerClass = UnitClass("player")
  local target = Auctionator.Shopping.gearTarget
  local class = target and target.class or playerClass
  if category == "GearRanged" and (class == "MAGE" or class == "PRIEST" or class == "WARLOCK") then
    return wandGear
  end
  return gearByCategory[category]
end

local vendorByCategory = {
  VendorTrash = { name = "Trash", quality = Enum.ItemQuality.Poor },
  VendorCommon = { name = "Common - ALL", quality = Enum.ItemQuality.Common },
  VendorCommonTradeGoods = {
    name = "Common - Trade Goods", quality = Enum.ItemQuality.Common, classID = Enum.ItemClass.Tradegoods, order = 1,
  },
  VendorUncommon = { name = "Uncommon - ALL", quality = Enum.ItemQuality.Uncommon },
  VendorUncommonWeapons = {
    name = "Uncommon - Weapons", quality = Enum.ItemQuality.Uncommon, classID = Enum.ItemClass.Weapon, order = 1,
  },
  VendorUncommonArmors = {
    name = "Uncommon - Armors", quality = Enum.ItemQuality.Uncommon, classID = Enum.ItemClass.Armor, order = 2,
  },
  VendorUncommonTradeGoods = {
    name = "Uncommon - Trade Goods", quality = Enum.ItemQuality.Uncommon, classID = Enum.ItemClass.Tradegoods, order = 3,
  },
  VendorRare = { name = "Rare", quality = Enum.ItemQuality.Rare },
  VendorEpic = { name = "Epic", quality = Enum.ItemQuality.Epic },
}

function Auctionator.Shopping.GetVendorSuggestion(category)
  return vendorByCategory[category]
end

local reagentBagSubclass = Enum.ItemContainerSubclass and Enum.ItemContainerSubclass.Reagent or 11
local containerByCategory = {
  ContainerBags = { name = "Bags", order = 1, classID = Enum.ItemClass.Container, subClassID = 0 },
  ContainerReagents = { name = "Reagents", order = 2, classID = Enum.ItemClass.Container, subClassID = reagentBagSubclass },
  ContainerAmmo = { name = "Ammo", order = 3, classID = Enum.ItemClass.Quiver },
}

function Auctionator.Shopping.GetContainerSuggestion(category)
  local container = containerByCategory[category]
  if not container or not container.classID then return end
  if category == "ContainerAmmo" then
    local _, class = UnitClass("player")
    if class ~= "HUNTER" then return end
  end
  return container
end

local recipeByCategory = {}

local function UpdateRecipeProfessions()
  wipe(recipeByCategory)
  if not GetProfessions or not GetProfessionInfo then
    return
  end
  local professions = { GetProfessions() }
  local getSubclassName = C_Item.GetItemSubClassInfo or GetItemSubClassInfo
  for index = 1, 6 do
    local profession = professions[index]
    if profession then
      local name, _, rank, _, _, _, skillLine, bonus = GetProfessionInfo(profession)
      if name and type(rank) == "number" and not (issecretvalue and issecretvalue(rank)) then
        local category = "Recipes:" .. tostring(skillLine or name)
        local subclass
        if getSubclassName then
          for id = 0, 20 do
            local subclassName = getSubclassName(Enum.ItemClass.Recipe, id)
            if subclassName and subclassName:lower() == name:lower() then
              subclass = id
              break
            end
          end
        end
        if (issecretvalue and issecretvalue(bonus)) or type(bonus) ~= "number" then bonus = 0 end
        recipeByCategory[category] = { name = name, rank = rank, bonus = bonus, subclass = subclass }
      end
    end
  end
end

function Auctionator.Shopping.GetRecipeSuggestion(category)
  return recipeByCategory[category]
end

local function NewSuggestions(includeVendor)
  local suggestions = {}
  UpdateRecipeProfessions()
  for category in pairs(containerByCategory) do
    if Auctionator.Shopping.GetContainerSuggestion(category) then
      suggestions[category] = {}
    end
  end
  for category in pairs(recipeByCategory) do
    suggestions[category] = {}
  end
  if includeVendor then
    for category in pairs(vendorByCategory) do
      suggestions[category] = {}
    end
  end
  for category in pairs(gearByCategory) do
    suggestions[category] = {}
  end
  return suggestions
end

local function BuildSuggestions(scan, level)
  local suggestions, seen = NewSuggestions(true), {}
  local bestFoods = {}
  local firstAidRank = math.max(GetSkillRank(firstAidSkillLine), GetSkillRank(foreverFirstAidSkillLine))
  local potionResources = { Health = true }
  local maxMana = UnitPowerMax("player", Enum.PowerType.Mana)
  local minimumDrinkValue
  if not (issecretvalue and issecretvalue(maxMana)) and type(maxMana) == "number" then
    minimumDrinkValue = maxMana / 2
    potionResources.Mana = maxMana > 0
  end
  local maxRage = UnitPowerMax("player", Enum.PowerType.Rage)
  if not (issecretvalue and issecretvalue(maxRage)) and type(maxRage) == "number" then
    potionResources.Rage = maxRage > 0
  end
  local minimumFoodValue
  local maxHealth = UnitHealthMax("player")
  if not (issecretvalue and issecretvalue(maxHealth)) and type(maxHealth) == "number" and maxHealth > 0 then
    minimumFoodValue = maxHealth / 2
  end

  for _, item in pairs(scan.items) do
    if item.requiredLevel <= level and item.requiredFirstAid <= firstAidRank then
      local category = item.category
      if category == "Potions" or category == "Burst" then
        GetSuggestedPotionOrElixirDetails(scan, item)
        category = item.stat and item.category or nil
      end
      if (category == "Drinks" and item.value == nil)
          or (category == "Foods" and (item.value == nil or item.stat == nil
            or (item.stat ~= "" and item.statValue == nil))) then
        local itemID = item.itemID
        if not itemID then
          local name = Auctionator.Search.SplitAdvancedSearch(item.term).searchString
          itemID = C_Item.GetItemInfoInstant(name)
        end
        if itemID then
          local _, value, stat, statValue = FoodOrDrink(itemID)
          if value ~= nil then
            item.value = value
            if category == "Foods" then
              item.stat = stat or ""
              item.statValue = statValue
              RememberSuggestedStat(item)
            end
          elseif not scan.requestedFoodOrDrinks[itemID] then
            scan.requestedFoodOrDrinks[itemID] = true
            Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
              QueueRefresh(scan)
            end)
          end
        end
      end
      if category == "Foods" and item.stat ~= nil and Auctionator.Shopping.IsSuggestedStatEnabled(category, item.stat) then
        local best = bestFoods[item.stat]
        local statValue = item.statValue or 0
        local healing = item.value or 0
        if not best or statValue > (best.statValue or 0)
            or (statValue == (best.statValue or 0) and healing > (best.value or 0))
            or (statValue == (best.statValue or 0) and healing == (best.value or 0) and item.term < best.term) then
          bestFoods[item.stat] = item
        end
      end
      local meetsRecoveryRequirement = (category ~= "Drinks" or (minimumDrinkValue and (item.value or 0) > minimumDrinkValue))
        and (category ~= "Foods" or (minimumFoodValue and (item.value or 0) >= minimumFoodValue
          and Auctionator.Shopping.IsSuggestedStatEnabled(category, item.stat or "")))
        and (category ~= "Potions" or potionResources[item.stat])
      local meetsStatRequirement = true
      if category == "Elixirs" or category == "Burst" then
        local stat = GetSuggestedPotionOrElixirDetails(scan, item)
        meetsStatRequirement = stat and Auctionator.Shopping.IsSuggestedStatEnabled(category, stat)
      end
      if category and meetsRecoveryRequirement and meetsStatRequirement then
        if not suggestions[category] then
          suggestions[category] = {}
          seen[category] = {}
        end
        if not seen[category][item.term] then
          seen[category][item.term] = true
          table.insert(suggestions[category], item.term)
        end
      end
    end
  end

  for _, item in pairs(bestFoods) do
    if not seen.Foods then
      seen.Foods = {}
    end
    if not suggestions.Foods then
      suggestions.Foods = {}
    end
    if not seen.Foods[item.term] then
      seen.Foods[item.term] = true
      table.insert(suggestions.Foods, item.term)
    end
  end

  for _, terms in pairs(suggestions) do
    table.sort(terms)
  end

  return suggestions
end

local function RefreshLists(scan, level)
  Auctionator.Shopping.ListManager:UpdateSuggestedLists(BuildSuggestions(scan, level))
end

QueueRefresh = function(scan)
  if scan.refreshQueued then
    return
  end
  scan.refreshQueued = true
  C_Timer.After(0.2, function()
    scan.refreshQueued = false
    if currentScan == scan then
      RefreshLists(scan, UnitLevel("player"))
    end
  end)
end

function Auctionator.Shopping.GetAlternateGearScale()
  local pawn = Poise
  if pawn and pawn.char and pawn.Scales and pawn.Scales.Second then
    return pawn.Scales:Second()
  end
end

function Auctionator.Shopping.GenerateGearSuggestions()
  local suggestions = {}
  for category in pairs(gearByCategory) do
    suggestions[category] = {}
  end
  Auctionator.Shopping.ListManager:UpdateSuggestedLists(suggestions, true)
end

function Auctionator.Shopping.GenerateSuggestions(silent)
  if not currentScan then
    local items = GetSavedSuggestionItems()
    if not items then
      Auctionator.Shopping.ListManager:UpdateSuggestedLists(NewSuggestions(true))
      if not silent then
        Auctionator.Utilities.Message(AUCTIONATOR_L_GENERATE_SUGGESTIONS_NO_SCAN)
      end
      return
    end
    currentScan = { items = items, requestedElixirs = {}, requestedFoodOrDrinks = {} }
  end

  RefreshLists(currentScan, UnitLevel("player"))
end

function Auctionator.Shopping.SetSuggestedStatEnabled(category, stat, enabled)
  AUCTIONATOR_SUGGESTION_FILTERS = AUCTIONATOR_SUGGESTION_FILTERS or {}
  local filters = AUCTIONATOR_SUGGESTION_FILTERS
  local key = category:lower()
  filters[key] = filters[key] or {}
  if enabled then
    filters[key][stat] = nil
  else
    filters[key][stat] = false
  end
  Auctionator.Shopping.GenerateSuggestions(true)
end

local function GetSuggestionItem(itemID, subclass)
  local name, _, _, _, requiredLevel = C_Item.GetItemInfo(itemID)
  if not name or not requiredLevel then
    return
  end

  local category, value, stat, statValue = categories[subclass], nil, nil, nil
  local requiredFirstAid = 0
  if subclass == foodAndDrink then
    category, value, stat, statValue = FoodOrDrink(itemID)
    if category == "Foods" then
      stat = stat or ""
    end
  elseif subclass == bandage then
    requiredFirstAid = BandageFirstAidRequirement(itemID)
    value = BandageHealing(itemID)
    if not requiredFirstAid then
      return
    end
  end
  if category then
    return {
      category = category,
      itemID = itemID,
      value = value,
      stat = stat,
      statValue = statValue,
      requiredLevel = requiredLevel,
      requiredFirstAid = requiredFirstAid,
      term = Auctionator.Search.ReconstituteAdvancedSearch({
        searchString = name,
        isExact = true,
      }),
    }
  end
end

local function GetArmorSubclass(level, targetClass)
  local _, playerClass = UnitClass("player")
  local class = targetClass or playerClass
  local armor = Enum.ItemArmorSubclass
  local subclass = armor.Cloth
  if class == "HUNTER" or class == "SHAMAN" then
    subclass = level >= 40 and armor.Mail or armor.Leather
  elseif class == "WARRIOR" or class == "PALADIN" then
    subclass = level >= 40 and armor.Plate or armor.Mail
  elseif class == "DRUID" or class == "ROGUE" then
    subclass = armor.Leather
  end

  return subclass
end

function Auctionator.Shopping.GetSuggestedSearchFilters(category)
  local container = Auctionator.Shopping.GetContainerSuggestion(category)
  if container then
    return { { classID = container.classID, subClassID = container.subClassID } }, UnitLevel("player")
  end
  local recipe = recipeByCategory[category]
  if recipe then
    return { { classID = Enum.ItemClass.Recipe, subClassID = recipe.subclass } }
  end
  local vendor = vendorByCategory[category]
  if vendor then
    local filters = vendor.classID and { { classID = vendor.classID } } or nil
    return filters, nil, vendor.quality
  end
  local gear = Auctionator.Shopping.GetGearSuggestion(category)
  if gear then
    local target = Auctionator.Shopping.gearTarget
    local level = target and target.level or UnitLevel("player")
    if gear.filters then
      return gear.filters, level
    end
    local filters = {}
    local subclass = GetArmorSubclass(level, target and target.class)
    for _, inventoryType in ipairs(gear.armorTypes) do
      table.insert(filters, GearFilter(armorClass, inventoryType, subclass))
    end
    return filters, level
  end
  if category == "Foods" or category == "Drinks" then
    return { { classID = Enum.ItemClass.Consumable, subClassID = foodAndDrink } }
  end
  if category == "Burst" then
    return { { classID = Enum.ItemClass.Consumable, subClassID = potion } }
  end
  for subclass, name in pairs(categories) do
    if name == category then
      return { { classID = Enum.ItemClass.Consumable, subClassID = subclass } }
    end
  end
end

function Auctionator.Shopping.GetEquippedGearScores(category, scale)
  local gear = gearByCategory[category]
  local upgrades = Poise and Poise.Upgrades
  local scales = Poise and Poise.Scales
  if not gear or not upgrades or not upgrades.Check then
    return "N/A"
  end

  scale = scale or (scales and scales.Main and scales:Main())
  local scores = {}
  for _, slot in ipairs(gear.slots) do
    local link = GetInventoryItemLink("player", slot)
    local verdict = link and upgrades:Check(link, scale)
    local score = not link and 0 or (type(verdict) == "table" and ((verdict.byHand and verdict.byHand[slot]) or verdict.score))
    table.insert(scores, type(score) == "number" and ("%.1f"):format(score) or "N/A")
  end
  return table.concat(scores, "/")
end

function Auctionator.Shopping.GetMinimumGearUpgrade()
  local value = AUCTIONATOR_UPGRADE_CONFIG and tonumber(AUCTIONATOR_UPGRADE_CONFIG.minimumUpgrade)
  return math.max(0, math.min(100, value or 0))
end

function Auctionator.Shopping.SetMinimumGearUpgrade(value)
  AUCTIONATOR_UPGRADE_CONFIG = AUCTIONATOR_UPGRADE_CONFIG or {}
  AUCTIONATOR_UPGRADE_CONFIG.minimumUpgrade = math.floor(math.max(0, math.min(100, tonumber(value) or 0)) + 0.5)
end

local function FilterGearUpgrades(gear, rows, callback, scale, target)
  local upgrades = Poise and Poise.Upgrades
  if not upgrades or not upgrades.Check then
    Auctionator.Utilities.Message(AUCTIONATOR_L_GEAR_REQUIRES_PAWN_FOREVER)
    callback({})
    return
  end

  local scales = Poise.Scales
  scale = scale or (scales and scales.Main and scales:Main())
  local eligibleSlots = {}
  for _, slot in ipairs(gear.slots) do
    eligibleSlots[slot] = true
  end
  local pending, accepted = {}, {}
  local minimumUpgrade = Auctionator.Shopping.GetMinimumGearUpgrade()
  local diagnostics = { checked = 0, unusable = 0, notUpgrade = 0, wrongSlot = 0, belowMinimum = 0, invalid = 0 }
  local minScore, maxScore
  for index, row in ipairs(rows) do
    if row.itemKey and (row.totalQuantity or 0) > 0 then
      pending[index] = row
    end
  end

  local deadline = GetTime() + 3
  local function CheckRows()
    for index, row in pairs(pending) do
      local key = row.itemKey
      local link = row.itemLink or Auctionator.Utilities.GetItemLinkFromItemKey(key)
      if not link and (key.itemSuffix or 0) == 0 then
        local _, baseLink, _, itemLevel = C_Item.GetItemInfo(key.itemID)
        if not key.itemLevel or key.itemLevel == 0 or key.itemLevel == itemLevel then
          link = baseLink
        end
      end

      local verdict
      if link then
        if target then
          local parts = DaylightUI and DaylightUI.Win and DaylightUI.Win.Parts
          local alts = parts and parts.PawnAlts
          if alts and alts.CheckTarget then
            verdict = alts.CheckTarget(link, target.key, target.level)
          else
            verdict = false
          end
        else
          verdict = upgrades:Check(link, scale)
        end
      end
      if verdict ~= nil then
        pending[index] = nil
        diagnostics.checked = diagnostics.checked + 1
        local meetsMinimum = type(verdict) == "table" and (
          (type(verdict.gain) == "number" and verdict.gain >= minimumUpgrade)
          or (type(verdict.gain) ~= "number" and (minimumUpgrade == 0 or verdict.empty))
        )
        if type(verdict) ~= "table" then
          diagnostics.invalid = diagnostics.invalid + 1
        else
          local score = (verdict.byHand and verdict.byHand[verdict.slot]) or verdict.score
          if type(score) == "number" then
            minScore = minScore and math.min(minScore, score) or score
            maxScore = maxScore and math.max(maxScore, score) or score
          end
          if not verdict.usable then
            diagnostics.unusable = diagnostics.unusable + 1
          elseif not verdict.upgrade then
            diagnostics.notUpgrade = diagnostics.notUpgrade + 1
          elseif not eligibleSlots[verdict.slot] then
            diagnostics.wrongSlot = diagnostics.wrongSlot + 1
          elseif not meetsMinimum then
            diagnostics.belowMinimum = diagnostics.belowMinimum + 1
          end
        end
        if type(verdict) == "table" and verdict.usable and verdict.upgrade and eligibleSlots[verdict.slot]
            and meetsMinimum then
          row.itemLink = link
          row.gearUpgradePercent = verdict.gain or false
          row.gearScore = (verdict.byHand and verdict.byHand[verdict.slot]) or verdict.score
          if not verdict.gain and upgrades.GainText then
            row.gearUpgradeText = upgrades.GainText(verdict, true)
          end
          accepted[index] = row
        end
      elseif not link then
        C_Item.RequestLoadItemDataByID(key.itemID)
      end
    end

    if next(pending) and GetTime() < deadline then
      C_Timer.After(0.15, CheckRows)
      return
    end

    local unresolved = 0
    for _ in pairs(pending) do
      unresolved = unresolved + 1
    end
    local range = minScore and ("%.1f ~ %.1f"):format(minScore, maxScore) or "N/A"
    Auctionator.Utilities.Message(("[Gear] %s Poise: checked=%d, unusable=%d, not upgrade=%d, wrong slot=%d, below %d%% or unknown=%d, invalid=%d, unresolved=%d, scores=%s"):format(
      gear.name, diagnostics.checked, diagnostics.unusable, diagnostics.notUpgrade, diagnostics.wrongSlot, minimumUpgrade, diagnostics.belowMinimum, diagnostics.invalid, unresolved, range))
    local results = {}
    for index = 1, #rows do
      if accepted[index] then
        table.insert(results, accepted[index])
      end
    end
    callback(results)
  end
  CheckRows()
end

local function FilterVendorProfit(vendor, rows, callback)
  local accepted = {}
  local waiting, finished = 1, false

  local function Finish()
    if finished then
      return
    end
    finished = true
    local results = {}
    for index, row in ipairs(rows) do
      if accepted[index] then
        table.insert(results, row)
      end
    end
    callback(results)
  end

  local function CheckPrice(index, row)
    if finished then
      return
    end
    local info = { C_Item.GetItemInfo(row.itemKey.itemID) }
    local sellPrice = info[Auctionator.Constants.ITEM_INFO.SELL_PRICE]
    if info[3] == vendor.quality and sellPrice
        and (not vendor.classID or info[Auctionator.Constants.ITEM_INFO.CLASS] == vendor.classID) then
      local profit = sellPrice - row.minPrice
      local withinTradeGoodsTolerance = vendor.classID == Enum.ItemClass.Tradegoods
        and profit * 100 >= -row.minPrice
      if profit > 0 or withinTradeGoodsTolerance then
        row.vendorProfit = profit
        accepted[index] = true
      end
    end
    waiting = waiting - 1
    if waiting == 0 then
      Finish()
    end
  end

  for index, row in ipairs(rows) do
    local itemID = row.itemKey and row.itemKey.itemID
    if itemID and itemID > 0 and (row.totalQuantity or 0) > 0 and (row.minPrice or 0) > 0 then
      waiting = waiting + 1
      Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
        CheckPrice(index, row)
      end)
    end
  end
  waiting = waiting - 1
  if waiting == 0 then
    Finish()
  else
    C_Timer.After(3, Finish)
  end
end

local function MatchesContainer(category, classID, subClassID)
  if category == "ContainerBags" then
    return classID == Enum.ItemClass.Container and subClassID == 0
  elseif category == "ContainerReagents" then
    return classID == Enum.ItemClass.Container and subClassID == reagentBagSubclass
  elseif category == "ContainerAmmo" then
    return Enum.ItemClass.Quiver ~= nil and classID == Enum.ItemClass.Quiver
  end
  return false
end

local function SmallestEquippedContainer(category)
  local minimum
  local toInventoryID = C_Container.ContainerIDToInventoryID or ContainerIDToInventoryID
  if not toInventoryID then return end
  for bag = 1, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
    local size = C_Container.GetContainerNumSlots(bag)
    if size and size > 0 then
      local slot = toInventoryID(bag)
      local link = slot and GetInventoryItemLink("player", slot)
      if not link then return end
      local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(link)
      if classID == nil or subClassID == nil then return end
      if MatchesContainer(category, classID, subClassID) then
        minimum = math.min(minimum or size, size)
      end
    end
  end
  return minimum or 0
end

local function ContainerCapacity(itemID)
  local tooltip = C_TooltipInfo.GetItemByID(itemID)
  for _, line in ipairs(tooltip and tooltip.lines or {}) do
    local text = TooltipLineText(line)
    local slots = text:match("^%s*(%d+)%s+[Ss]lots?%f[%A]")
    if slots then return tonumber(slots) end
  end
end

local function FilterContainers(category, rows, callback)
  local minimum = SmallestEquippedContainer(category)
  if minimum == nil then
    Auctionator.Utilities.Message("Could not read equipped bags. Try the search again.")
    callback({})
    return
  end
  local accepted = {}
  local pending, finished = 1, false
  local deadline = GetTime() + 2.5
  local function Finish()
    if finished then return end
    finished = true
    local results = {}
    for index, row in ipairs(rows) do
      if accepted[index] then results[#results + 1] = row end
    end
    callback(results)
  end
  local function ItemReady()
    pending = pending - 1
    if pending == 0 then Finish() end
  end
  for index, row in ipairs(rows) do
    local itemID = row.itemKey and row.itemKey.itemID
    if itemID and itemID > 0 and (row.totalQuantity or 0) > 0 and (row.minPrice or 0) > 0 then
      pending = pending + 1
      Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
        if finished then return end
        local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
        local requiredLevel = select(5, C_Item.GetItemInfo(itemID))
        if not MatchesContainer(category, classID, subClassID) or type(requiredLevel) ~= "number"
            or (issecretvalue and issecretvalue(requiredLevel)) or requiredLevel > UnitLevel("player") then
          ItemReady()
          return
        end
        local function CheckCapacity()
          if finished then return end
          local slots = ContainerCapacity(itemID)
          if slots == nil and GetTime() < deadline then
            C_Timer.After(0.15, CheckCapacity)
            return
          end
          if slots and slots > minimum then
            row.containerSlots = slots
            row.value = slots
            accepted[index] = true
          end
          ItemReady()
        end
        CheckCapacity()
      end)
    end
  end
  ItemReady()
  if not finished then C_Timer.After(3, Finish) end
end

local daylightRecipeData, daylightRecipesByItem

local function GetDaylightRecipes(itemID, profession)
  local craft = DaylightUI and DaylightUI.Craft
  local data = craft and craft.SkillLearnData
  if type(data) ~= "table" then return end
  if daylightRecipeData ~= data then
    daylightRecipeData, daylightRecipesByItem = data, {}
    for spellID, details in pairs(data) do
      if type(details) == "table" and type(details[4]) == "number" then
        local list = daylightRecipesByItem[details[4]] or {}
        list[#list + 1] = { id = spellID, line = details[1], out = details[6] }
        daylightRecipesByItem[details[4]] = list
      end
    end
  end
  local line = craft.SkillLearn and craft.SkillLearn.LINES and craft.SkillLearn.LINES[profession.name]
  local matches = {}
  for _, entry in ipairs(daylightRecipesByItem[itemID] or {}) do
    if line and entry.line == line then matches[#matches + 1] = entry end
  end
  return matches
end

local function GetRecipeSkillColor(entries, skill)
  local craft = DaylightUI and DaylightUI.Craft
  local ranges = craft and craft.SkillRanges
  if not (ranges and ranges.Of and entries and #entries > 0) then return end
  local color
  for _, entry in ipairs(entries) do
    local t = ranges.Of(entry.id)
    if not t then return end
    local current = skill < t[2] and "ffff8040" or skill < t[3] and "ffffff00"
      or skill < t[4] and "ff20c020" or "ff808080"
    if color and color ~= current then return end
    color = current
  end
  return color
end

local function CheckRecipeUpgrade(link)
  local parts = DaylightUI and DaylightUI.Win and DaylightUI.Win.Parts
  if not parts then return false end
  local current = parts.PawnTiles and parts.PawnTiles.IsUpgrade
  local alts = parts.PawnAlts and parts.PawnAlts.Check
  local currentResult = current and current(link)
  if currentResult == true then return true end
  local altResult = alts and alts(link)
  if type(altResult) == "table" and #altResult > 0 then return true end
  if (current and currentResult == nil) or (alts and altResult == nil) then return nil end
  return false
end

local function FilterRecipes(recipe, rows, callback)
  local accepted = {}
  local pending, finished = 1, false
  local deadline = GetTime() + 2.5

  local function Finish()
    if finished then return end
    finished = true
    local results = {}
    for index, row in ipairs(rows) do
      if accepted[index] then table.insert(results, row) end
    end
    callback(results)
  end

  local function ItemReady()
    pending = pending - 1
    if pending == 0 then Finish() end
  end

  for index, row in ipairs(rows) do
    local itemID = row.itemKey and row.itemKey.itemID
    if itemID and itemID > 0 and (row.totalQuantity or 0) > 0 and (row.minPrice or 0) > 0 then
      pending = pending + 1
      Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
        if finished then return end
        local _, _, _, _, _, classID, subclass = C_Item.GetItemInfoInstant(itemID)
        local tooltip = C_TooltipInfo.GetItemByID(itemID)
        if classID == Enum.ItemClass.Recipe and tooltip and tooltip.lines and #tooltip.lines > 0 then
          local known, requiredRank, matchesProfession = false, nil, false
          for _, line in ipairs(tooltip.lines) do
            local text = TooltipLineText(line):lower():gsub("%s+", " ")
            if text:find("already known", 1, true) then known = true end
            local required = text:match("^%s*requires%s+(.+)$")
            if required then
              local skillName, rank = required:match("^(.-)%s*%(%s*(%d+)%s*%)%s*$")
              skillName = skillName or required
              if skillName == recipe.name:lower() then
                matchesProfession = true
                requiredRank = tonumber(rank) or 1
              end
            end
          end
          if not known and ((recipe.subclass and subclass == recipe.subclass) or matchesProfession) then
            local rank = requiredRank or 1
            row.recipeGroup = rank <= recipe.rank and 1 or 2
            row.stat = row.recipeGroup == 2 and tostring(rank) or "Can learn now"
            local entries = GetDaylightRecipes(itemID, recipe)
            if row.recipeGroup == 1 then
              row.recipeSkillColor = GetRecipeSkillColor(entries, recipe.rank + recipe.bonus)
            end
            local parts = DaylightUI and DaylightUI.Win and DaylightUI.Win.Parts
            if parts and (parts.PawnTiles or parts.PawnAlts) then
              for _, entry in ipairs(entries or {}) do
                if type(entry.out) == "number" and entry.out > 0 then
                  pending = pending + 1
                  Item:CreateFromItemID(entry.out):ContinueOnItemLoad(function()
                    if finished then return end
                    local _, link = C_Item.GetItemInfo(entry.out)
                    local function Check()
                      if finished then return end
                      local result = link and CheckRecipeUpgrade(link)
                      if result == nil and GetTime() < deadline then
                        C_Timer.After(0.15, Check)
                        return
                      end
                      if result then row.recipeUpgrade = true end
                      ItemReady()
                    end
                    Check()
                  end)
                end
              end
            end
            row.searchTerm = Auctionator.Search.ReconstituteAdvancedSearch({
              searchString = C_Item.GetItemInfo(itemID), isExact = true,
            })
            accepted[index] = true
          end
        end
        ItemReady()
      end)
    end
  end
  ItemReady()
  if not finished then C_Timer.After(3, Finish) end
end

function Auctionator.Shopping.FilterSuggestedSearchResults(category, rows, callback, gearScale, gearTarget)
  local container = Auctionator.Shopping.GetContainerSuggestion(category)
  if container then
    FilterContainers(category, rows, callback)
    return
  end
  local recipe = recipeByCategory[category]
  if recipe then
    FilterRecipes(recipe, rows, callback)
    return
  end
  local vendor = vendorByCategory[category]
  if vendor then
    FilterVendorProfit(vendor, rows, callback)
    return
  end
  local gear = Auctionator.Shopping.GetGearSuggestion(category)
  if gear then
    FilterGearUpgrades(gear, rows, callback, gearScale, gearTarget)
    return
  end
  local scan = { items = {}, requestedFoodOrDrinks = {} }
  local candidates, requested = {}, {}
  local pending, finished = 1, false

  local function Finish()
    if finished then
      return
    end
    finished = true
    local suggestions = BuildSuggestions(scan, UnitLevel("player"))
    local terms = {}
    for _, term in ipairs(suggestions[category] or {}) do
      terms[term] = true
    end
    local results = {}
    for _, row in ipairs(rows) do
      local candidate = row.itemKey and candidates[row.itemKey.itemID]
      if candidate and terms[candidate.term] and (row.totalQuantity or 0) > 0 then
        row.searchTerm = candidate.term
        row.stat = candidate.stat or ""
        row.foodStatValue = candidate.statValue
        row.value = candidate.value or 0
        table.insert(results, row)
      end
    end
    callback(results)
  end

  local function ItemReady()
    pending = pending - 1
    if pending == 0 then
      Finish()
    end
  end

  for _, row in ipairs(rows) do
    local itemID = row.itemKey and row.itemKey.itemID
    if itemID and itemID > 0 and (row.totalQuantity or 0) > 0 and not requested[itemID] then
      requested[itemID] = true
      pending = pending + 1
      Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
        if finished then
          return
        end
        local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(itemID)
        local candidate = class == Enum.ItemClass.Consumable and GetSuggestionItem(itemID, subclass)
        local function AddCandidate(stat, value, effectCategory)
          if candidate then
            if stat and stat ~= "" then
              candidate.stat, candidate.value = stat, value
              candidate.damageSchoolParsed = true
              candidate.category = effectCategory or candidate.category
            end
            RememberSuggestedStat(candidate)
            if candidate.category == category then
              candidates[itemID] = candidate
              table.insert(scan.items, candidate)
            end
          end
          ItemReady()
        end
        if candidate and (subclass == elixir or subclass == potion) then
          local stat, value, spellID, effectCategory = Auctionator.Shopping.GetPotionOrElixirStat(itemID)
          if spellID then
            Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(function()
              if not finished then
                local loadedStat, loadedValue, _, loadedCategory = Auctionator.Shopping.GetPotionOrElixirStat(itemID)
                AddCandidate(loadedStat, loadedValue, loadedCategory)
              end
            end)
          else
            AddCandidate(stat, value, effectCategory)
          end
        else
          AddCandidate()
        end
      end)
    end
  end
  ItemReady()
  if not finished then
    C_Timer.After(3, Finish)
  end
end

local function ScanCompleted(event, rows)
  RememberSavedSuggestedStats()
  for _, item in ipairs(currentScan and currentScan.items or GetSavedSuggestionItems() or {}) do
    RememberSuggestedStat(item)
  end
  local scan = { items = {}, requestedElixirs = {}, requestedFoodOrDrinks = {} }
  currentScan = scan
  local state = Auctionator.SavedState
  state.SuggestedConsumablesByRealm = state.SuggestedConsumablesByRealm or {}
  state.SuggestedConsumablesByRealm[Auctionator.Variables.GetConnectedRealmRoot()] = scan.items
  local seen = {}
  local isReplicate = event == Auctionator.FullScan.Events.ScanComplete

  for _, row in ipairs(rows) do
    local itemID
    if isReplicate then
      if (row.replicateInfo[3] or 0) > 0 and (row.replicateInfo[10] or 0) > 0 then
        itemID = row.replicateInfo[17]
      end
    elseif row.itemKey then
      itemID = row.itemKey.itemID
    end

    if itemID and itemID > 0 and not seen[itemID] then
      seen[itemID] = true
      local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(itemID)
      if class == Enum.ItemClass.Consumable and (categories[subclass] or subclass == foodAndDrink) then
        Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
          if currentScan == scan then
            local item = GetSuggestionItem(itemID, subclass)
            if item then
              table.insert(scan.items, item)
              RememberSuggestedStat(item)
              if subclass == potion or subclass == elixir then
                GetSuggestedPotionOrElixirDetails(scan, item)
              end
              QueueRefresh(scan)
            end
          end
        end)
      end
    end
  end

  QueueRefresh(scan)
end

Auctionator.EventBus:Register({ ReceiveEvent = function(_, event, rows)
  ScanCompleted(event, rows)
end }, {
  Auctionator.FullScan.Events.ScanComplete,
  Auctionator.IncrementalScan.Events.ScanComplete,
})

local characterFrame = CreateFrame("Frame")
characterFrame:RegisterEvent("PLAYER_LEVEL_UP")
characterFrame:RegisterEvent("SKILL_LINES_CHANGED")
characterFrame:RegisterEvent("CHAT_MSG_SKILL")
characterFrame:SetScript("OnEvent", function(_, event, value)
  if not currentScan then
    if event == "SKILL_LINES_CHANGED" and Auctionator.Shopping.ListManager then
      Auctionator.Shopping.GenerateSuggestions(true)
    end
    return
  end

  if event == "PLAYER_LEVEL_UP" then
    RefreshLists(currentScan, value)
  elseif event == "SKILL_LINES_CHANGED"
      or (value and not (issecretvalue and issecretvalue(value)) and value:find("First Aid", 1, true)) then
    QueueRefresh(currentScan)
  end
end)
