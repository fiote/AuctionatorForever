local PRICE_COLUMN_WIDTH = 128

local SHOPPING_LIST_TABLE_LAYOUT = {
  {
    headerTemplate = "AuctionatorStringColumnHeaderTemplate",
    headerParameters = { "minPrice" },
    headerText = AUCTIONATOR_L_RESULTS_PRICE_COLUMN,
    cellTemplate = "AuctionatorShoppingPriceCellTemplate",
    cellParameters = { "minPrice" },
    width = PRICE_COLUMN_WIDTH
  },
  {
    headerTemplate = "AuctionatorStringColumnHeaderTemplate",
    headerParameters = { "name" },
    headerText = AUCTIONATOR_L_RESULTS_NAME_COLUMN,
    cellTemplate = "AuctionatorItemKeyCellTemplate"
  },
  {
    headerTemplate = "AuctionatorStringColumnHeaderTemplate",
    headerParameters = { "itemLevel" },
    headerText = AUCTIONATOR_L_ITEM_LEVEL,
    cellTemplate = "AuctionatorStringCellTemplate",
    cellParameters = { "itemLevel" },
    defaultHide = true,
    width = 70,
  },
  {
    headerTemplate = "AuctionatorStringColumnHeaderTemplate",
    headerParameters = { "isOwned" },
    headerText = AUCTIONATOR_L_OWNED_COLUMN,
    cellTemplate = "AuctionatorStringCellTemplate",
    cellParameters = { "isOwned" },
    defaultHide = true,
    width = 70,
  },
  {
    headerTemplate = "AuctionatorStringColumnHeaderTemplate",
    headerText = AUCTIONATOR_L_RESULTS_AVAILABLE_COLUMN,
    headerParameters = { "totalQuantity" },
    cellTemplate = "AuctionatorStringCellTemplate",
    cellParameters = { "available" },
    width = 70
  },
  {
    headerTemplate = "AuctionatorStringColumnHeaderTemplate",
    headerParameters = { "value" },
    headerText = AUCTIONATOR_L_RESULTS_VALUE_COLUMN,
    cellTemplate = "AuctionatorShoppingPriceCellTemplate",
    cellParameters = { "valueDisplay", true },
    width = 70,
  },
  {
    headerTemplate = "AuctionatorStringColumnHeaderTemplate",
    headerParameters = { "stat" },
    headerText = AUCTIONATOR_L_RESULTS_STAT_COLUMN,
    cellTemplate = "AuctionatorStringCellTemplate",
    cellParameters = { "statDisplay" },
    width = 105,
  }
}

AuctionatorShoppingTabDataProviderMixin = CreateFromMixins(AuctionatorDataProviderMixin, AuctionatorItemKeyLoadingMixin)

function AuctionatorShoppingTabDataProviderMixin:OnLoad()
  Auctionator.Debug.Message("AuctionatorShoppingTabDataProviderMixin:OnLoad()")

  self:SetUpEvents()

  AuctionatorDataProviderMixin.OnLoad(self)
  AuctionatorItemKeyLoadingMixin.OnLoad(self)
end

function AuctionatorShoppingTabDataProviderMixin:ShouldDisplayGearQualityIcon()
  return true
end

function AuctionatorShoppingTabDataProviderMixin:SetUpEvents()
  Auctionator.EventBus:RegisterSource(self, "Shopping List Data Provider")

  Auctionator.EventBus:Register( self, {
    Auctionator.Shopping.Tab.Events.SearchStart,
    Auctionator.Shopping.Tab.Events.SearchEnd,
    Auctionator.Shopping.Tab.Events.SearchIncrementalUpdate,
  })
end

function AuctionatorShoppingTabDataProviderMixin:ReceiveEvent(eventName, eventData, ...)
  if eventName == Auctionator.Shopping.Tab.Events.SearchStart then
    local category, listName = ...
    self.isDaylightCraftingSearch = listName == "DaylightUI: Crafting list"
    local getContainer = Auctionator.Shopping.GetContainerSuggestion
    self.isContainerSearch = getContainer and getContainer(category) ~= nil
    local getRecipe = Auctionator.Shopping.GetRecipeSuggestion
    self.isRecipeSearch = getRecipe and getRecipe(category) ~= nil
    local getGear = Auctionator.Shopping.GetGearSuggestion
    self.isGearSearch = getGear and getGear(category) ~= nil
    local getVendor = Auctionator.Shopping.GetVendorSuggestion
    local vendor = getVendor and getVendor(category)
    self.isVendorSearch = vendor ~= nil
    self.isItemSearch = category ~= nil and not self.isRecipeSearch and not self.isGearSearch and not self.isVendorSearch and not self.isContainerSearch
    self.isVendorTradeGoods = vendor and vendor.classID == Enum.ItemClass.Tradegoods
    self.showFoodStatValue = category == "Foods"
    self.groupByStat = self.isRecipeSearch or category == "Foods" or category == "Elixirs" or category == "Potions" or category == "Burst"
    if self.isGearSearch or self.isVendorSearch or self.isRecipeSearch or self.isContainerSearch then
      if not self.sortBeforeSpecialSearch then
        self.sortBeforeSpecialSearch = {
          key = self.presetSort.key,
          direction = self.presetSort.direction,
          usingDefaultGroupedSort = self.usingDefaultGroupedSort,
        }
      end
      local direction = (self.isGearSearch or self.isRecipeSearch) and Auctionator.Constants.SORT.ASCENDING or Auctionator.Constants.SORT.DESCENDING
      self:SetPresetSort(self.isRecipeSearch and "minPrice" or "value", direction)
    else
      if self.sortBeforeSpecialSearch then
        local previous = self.sortBeforeSpecialSearch
        self:SetPresetSort(previous.key, previous.direction)
        self.usingDefaultGroupedSort = previous.usingDefaultGroupedSort
        self.sortBeforeSpecialSearch = nil
      end
      if self.groupByStat and not self.presetSort.key then
        self:UseDefaultGroupedSort()
      elseif not self.groupByStat and self.usingDefaultGroupedSort then
        self:SetPresetSort(nil, nil)
      end
    end
    self:Reset()
    self.onSearchStarted()
  elseif eventName == Auctionator.Shopping.Tab.Events.SearchEnd then
    self:AppendEntries(self:PrettifyData(eventData), true)
  elseif eventName == Auctionator.Shopping.Tab.Events.SearchIncrementalUpdate then
    self:AppendEntries(self:PrettifyData(eventData))
  end
end

local function FormatStat(stat, bonus)
  if stat ~= "" and bonus ~= nil then
    return ("%s %g"):format(stat, bonus)
  end
  return stat
end

local function FormatUpgradePercent(percent)
  if percent == false then
    return "-"
  end
  local quality = 1
  if percent >= 300 then
    quality = 5
  elseif percent >= 150 then
    quality = 4
  elseif percent >= 75 then
    quality = 3
  elseif percent >= 25 then
    quality = 2
  end
  local text = ("%d%%"):format(math.max(1, math.floor(percent + 0.5)))
  local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  return color and color.color:WrapTextInColorCode(text) or text
end

function AuctionatorShoppingTabDataProviderMixin:PrettifyData(entries)
  for _, entry in ipairs(entries) do
    if entry.containsOwnerItem then
      entry.isOwned = AUCTIONATOR_L_UNDERCUT_YES
    else
      entry.isOwned = ""
    end
    entry.available = FormatLargeNumber(entry.totalQuantity)
    entry.itemLevel = entry.itemKey.itemLevel
    -- Search completion sends the same entries as the incremental updates.
    if entry.vendorProfit ~= nil then
      entry.value = entry.vendorProfit
    elseif entry.gearUpgradePercent ~= nil then
      entry.value = entry.gearUpgradePercent or 0
      entry.valueDisplay = entry.gearUpgradeText or FormatUpgradePercent(entry.gearUpgradePercent)
    else
      entry.value = entry.value or 0
      entry.valueDisplay = entry.value
    end
    entry.stat = entry.stat or ""
    entry.statDisplay = FormatStat(entry.stat, self.showFoodStatValue and entry.foodStatValue or nil)
    if self.isRecipeSearch and entry.recipeSkillColor then
      entry.statDisplay = "|c" .. entry.recipeSkillColor .. entry.statDisplay .. "|r"
    end
    if not self.groupByStat then
      entry.startsStatGroup = nil
    end
  end

  return entries
end

function AuctionatorShoppingTabDataProviderMixin:ProcessItemKey(entry, itemKeyInfo)
  AuctionatorItemKeyLoadingMixin.ProcessItemKey(self, entry, itemKeyInfo)
  if self.isRecipeSearch or self.isContainerSearch or entry.gearUpgradePercent ~= nil or entry.vendorProfit ~= nil then
    return
  end

  local getRecoveryValue = Auctionator.Shopping.GetRecoveryValue
  local getPotionOrElixirStat = Auctionator.Shopping.GetPotionOrElixirStat
  if not getRecoveryValue then
    return
  end

  local itemID = entry.itemKey.itemID
  local function ApplyDetails(value, stat, foodStatValue)
    local statDisplay = FormatStat(stat, self.showFoodStatValue and foodStatValue or nil)
    local sortKey = self.presetSort.key
    local needsSort = (sortKey == "value" and entry.value ~= value)
      or (sortKey == "stat" and entry.stat ~= stat)
      or (self.groupByStat and (entry.stat ~= stat or (sortKey == "stat" and entry.value ~= value)))
    if entry.value == value and entry.stat == stat and entry.statDisplay == statDisplay then
      return
    end
    entry.value = value
    entry.valueDisplay = value
    entry.stat = stat
    entry.statDisplay = statDisplay
    self:SetDirty()
    if needsSort and not self.detailsSortQueued then
      self.detailsSortQueued = true
      C_Timer.After(0, function()
        self.detailsSortQueued = false
        local currentSortKey = self.presetSort.key
        if currentSortKey and (self.groupByStat or currentSortKey == "value" or currentSortKey == "stat") then
          self:Sort(currentSortKey, self.presetSort.direction)
        end
      end)
    end
  end

  local value, foodStat, foodStatValue = getRecoveryValue(itemID)
  local stat, effectValue = getPotionOrElixirStat(itemID)
  if value ~= nil and stat ~= nil then
    ApplyDetails(effectValue or value, foodStat or stat, foodStatValue)
  else
    local key = self:UniqueKey(entry)
    Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
      if self.insertedKeys[key] ~= entry then
        return
      end
      local loadedStat, loadedEffectValue, spellID = getPotionOrElixirStat(itemID)
      if spellID then
        Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(function()
          if self.insertedKeys[key] == entry then
            local spellStat, spellValue = getPotionOrElixirStat(itemID)
            ApplyDetails(spellValue or 0, spellStat or "")
          end
        end)
      else
        local loadedFoodValue, loadedFoodStat, loadedFoodStatValue = getRecoveryValue(itemID)
        ApplyDetails(loadedEffectValue or loadedFoodValue or 0, loadedFoodStat or loadedStat or "", loadedFoodStatValue)
      end
    end)
  end
end


function AuctionatorShoppingTabDataProviderMixin:UniqueKey(entry)
  return Auctionator.Utilities.ItemKeyString(entry.itemKey)
end

local COMPARATORS = {
  minPrice = Auctionator.Utilities.NumberComparator,
  name = Auctionator.Utilities.StringComparator,
  totalQuantity = Auctionator.Utilities.NumberComparator,
  itemLevel = Auctionator.Utilities.NumberComparator,
  isOwned = Auctionator.Utilities.StringComparator,
  value = Auctionator.Utilities.NumberComparator,
  stat = Auctionator.Utilities.StringComparator,
}

function AuctionatorShoppingTabDataProviderMixin:SetPresetSort(fieldName, sortDirection)
  self.usingDefaultGroupedSort = false
  AuctionatorDataProviderMixin.SetPresetSort(self, fieldName, sortDirection)
end

function AuctionatorShoppingTabDataProviderMixin:UseDefaultGroupedSort()
  self:SetPresetSort("value", Auctionator.Constants.SORT.DESCENDING)
  self.usingDefaultGroupedSort = true
end

function AuctionatorShoppingTabDataProviderMixin:ClearSort()
  if self.isRecipeSearch then
    self:SetPresetSort("minPrice", Auctionator.Constants.SORT.ASCENDING)
    self:Sort(self.presetSort.key, self.presetSort.direction)
  elseif self.isGearSearch or self.isVendorSearch or self.isContainerSearch then
    local direction = self.isGearSearch and Auctionator.Constants.SORT.ASCENDING or Auctionator.Constants.SORT.DESCENDING
    self:SetPresetSort("value", direction)
    self:Sort(self.presetSort.key, self.presetSort.direction)
  elseif self.groupByStat then
    self:UseDefaultGroupedSort()
    self:Sort(self.presetSort.key, self.presetSort.direction)
  else
    AuctionatorDataProviderMixin.ClearSort(self)
  end
end

function AuctionatorShoppingTabDataProviderMixin:Sort(fieldName, sortDirection)
  local comparator = COMPARATORS[fieldName](sortDirection, fieldName)

  if self.isRecipeSearch then
    table.sort(self.results, function(left, right)
      if left.recipeGroup ~= right.recipeGroup then
        return left.recipeGroup < right.recipeGroup
      end
      if left.minPrice ~= right.minPrice then
        return left.minPrice < right.minPrice
      end
      return left.sortingIndex < right.sortingIndex
    end)
    local previousGroup
    for _, entry in ipairs(self.results) do
      entry.startsStatGroup = previousGroup ~= entry.recipeGroup
      previousGroup = entry.recipeGroup
    end
    self:SetDirty()
    return
  end

  if self.groupByStat then
    local sortGroupsDescending = fieldName == "stat" and sortDirection == Auctionator.Constants.SORT.DESCENDING
    if fieldName == "stat" then
      comparator = Auctionator.Utilities.NumberComparator(Auctionator.Constants.SORT.DESCENDING, "value")
    end
    table.sort(self.results, function(left, right)
      local leftStat, rightStat = left.stat or "", right.stat or ""
      if leftStat == rightStat then
        return comparator(left, right)
      elseif leftStat == "" or rightStat == "" then
        return rightStat == ""
      elseif sortGroupsDescending then
        return leftStat > rightStat
      end
      return leftStat < rightStat
    end)
    local previousStat
    for _, entry in ipairs(self.results) do
      local stat = entry.stat or ""
      entry.startsStatGroup = previousStat ~= stat
      previousStat = stat
    end
    self:SetDirty()
    return
  end

  table.sort(self.results, function(left, right)
    return comparator(left, right)
  end)

  self:SetDirty()
end

function AuctionatorShoppingTabDataProviderMixin:GetTableLayout()
  return SHOPPING_LIST_TABLE_LAYOUT
end

function AuctionatorShoppingTabDataProviderMixin:GetDisplayIndexProvider()
  if not self.groupByStat then
    return
  end

  local rows = {}
  if self.isRecipeSearch then
    local groups = {
      { label = "Can learn now (all)", rank = 1 },
      { label = "Can learn now (upgrades)", rank = 1, upgrades = true },
      { label = "Requires more skill (all)", rank = 2 },
      { label = "Requires more skill (upgrades)", rank = 2, upgrades = true },
    }
    for _, group in ipairs(groups) do
      local headerAdded = false
      for index = 1, self:GetCount() do
        local entry = self:GetEntryAt(index)
        if entry.recipeGroup == group.rank and (not group.upgrades or entry.recipeUpgrade) then
          if not headerAdded then
            table.insert(rows, { label = group.label })
            headerAdded = true
          end
          table.insert(rows, index)
        end
      end
    end
    return CreateDataProvider(rows)
  end

  for index = 1, self:GetCount() do
    local entry = self:GetEntryAt(index)
    if entry.startsStatGroup then
      local stat = entry.stat or ""
      table.insert(rows, { label = stat ~= "" and stat or AUCTIONATOR_L_CONFIG_SUGGESTIONS_NO_STAT })
    end
    table.insert(rows, index)
  end
  return CreateDataProvider(rows)
end

local gearHiddenColumns = {
  [AUCTIONATOR_L_ITEM_LEVEL] = true,
  [AUCTIONATOR_L_RESULTS_STAT_COLUMN] = true,
}

function AuctionatorShoppingTabDataProviderMixin:GetForcedHiddenColumns()
  return self.isGearSearch and gearHiddenColumns or nil
end

local vendorColumnHideStates = {
  [AUCTIONATOR_L_RESULTS_PRICE_COLUMN] = false,
  [AUCTIONATOR_L_RESULTS_NAME_COLUMN] = false,
  [AUCTIONATOR_L_RESULTS_VALUE_COLUMN] = false,
  [AUCTIONATOR_L_ITEM_LEVEL] = true,
  [AUCTIONATOR_L_OWNED_COLUMN] = true,
  [AUCTIONATOR_L_RESULTS_AVAILABLE_COLUMN] = true,
  [AUCTIONATOR_L_RESULTS_STAT_COLUMN] = true,
}

local itemColumnHideStates = CopyTable(vendorColumnHideStates)
itemColumnHideStates[AUCTIONATOR_L_RESULTS_STAT_COLUMN] = false

local recipeColumnHideStates = CopyTable(itemColumnHideStates)
recipeColumnHideStates[AUCTIONATOR_L_RESULTS_VALUE_COLUMN] = true

local vendorTradeGoodsColumnHideStates = CopyTable(vendorColumnHideStates)
vendorTradeGoodsColumnHideStates[AUCTIONATOR_L_RESULTS_AVAILABLE_COLUMN] = false

local craftingColumnHideStates = CopyTable(vendorTradeGoodsColumnHideStates)
craftingColumnHideStates[AUCTIONATOR_L_RESULTS_VALUE_COLUMN] = true

function AuctionatorShoppingTabDataProviderMixin:CanCustomiseColumns()
  return not self.isVendorSearch and not self.isGearSearch and not self.isItemSearch and not self.isRecipeSearch and not self.isContainerSearch and not self.isDaylightCraftingSearch
end

function AuctionatorShoppingTabDataProviderMixin:GetColumnWidth(column)
  if self.isVendorSearch and column.headerText == AUCTIONATOR_L_RESULTS_VALUE_COLUMN then
    return PRICE_COLUMN_WIDTH
  end
  return column.width
end

function AuctionatorShoppingTabDataProviderMixin:GetColumnHideStates()
  if self.isDaylightCraftingSearch then
    return craftingColumnHideStates
  elseif self.isVendorSearch then
    return self.isVendorTradeGoods and vendorTradeGoodsColumnHideStates or vendorColumnHideStates
  elseif self.isGearSearch or self.isContainerSearch then
    return vendorColumnHideStates
  elseif self.isItemSearch then
    return itemColumnHideStates
  elseif self.isRecipeSearch then
    return recipeColumnHideStates
  end
  return Auctionator.Config.Get(Auctionator.Config.Options.COLUMNS_SHOPPING)
end

function AuctionatorShoppingTabDataProviderMixin:GetRowTemplate()
  return "AuctionatorShoppingResultsRowTemplate"
end
