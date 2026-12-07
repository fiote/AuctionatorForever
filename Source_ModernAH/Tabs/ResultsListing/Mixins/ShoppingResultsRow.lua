AuctionatorShoppingResultsRowMixin = CreateFromMixins(AuctionatorResultsRowTemplateMixin)

local SHOPPING_GEAR_ICON_SCALE = 0.5
local SHOPPING_GEAR_ICON_RIGHT_OFFSET = -8

local function EnsureRowGearQualityOverlay(row)
  if row.GearQualityRowOverlay then
    return
  end

  row.GearQualityRowOverlay = row:CreateTexture(nil, "OVERLAY", nil, 7)
  row.GearQualityRowOverlay:SetPoint("RIGHT", row, "RIGHT", SHOPPING_GEAR_ICON_RIGHT_OFFSET, 0)
  row.GearQualityRowOverlay:Hide()
end

local function ApplyRowGearQualityOverlay(row, qualityTier)
  EnsureRowGearQualityOverlay(row)

  if qualityTier and qualityTier >= 1 and qualityTier <= 5 then
    local atlas = ("Professions-ChatIcon-Quality-Tier%d"):format(qualityTier)
    row.GearQualityRowOverlay:SetAtlas(atlas, TextureKitConstants and TextureKitConstants.UseAtlasSize or true)

    local width, height = row.GearQualityRowOverlay:GetSize()
    if width and height and width > 0 and height > 0 then
      row.GearQualityRowOverlay:SetSize(width * SHOPPING_GEAR_ICON_SCALE, height * SHOPPING_GEAR_ICON_SCALE)
    end

    row.GearQualityRowOverlay:ClearAllPoints()
    row.GearQualityRowOverlay:SetPoint("RIGHT", row, "RIGHT", SHOPPING_GEAR_ICON_RIGHT_OFFSET, 0)
    row.GearQualityRowOverlay:Show()
  else
    row.GearQualityRowOverlay:Hide()
  end
end

local function debugtable(tab)
  fprint("=====================================")
  fprint("SIZE:", #tab)
  fprint("{")
  if not tab then
    fprint("nil")
  else
    for k,v in pairs(tab) do
      fprint('"'..k..'" = '..tostring(v))
    end
  end
  fprint("}")
  fprint("=====================================")
end

local verbose = false

local function fprint(...)
  if verbose then
    print(...)
  end
end

purchasing = nil
toretry = nil

local purchaseFeedbackFrames = setmetatable({}, { __mode = "kv" })

function AuctionatorShoppingResultsRowMixin:UpdatePurchaseFeedback()
  local feedback = self.rowData and self.rowData.purchaseFeedback
  local badge = self.PurchaseStatus
  badge:SetShown(feedback ~= nil)
  if feedback then
    badge:SetFrameLevel(self:GetFrameLevel() + 5)
    badge.Label:SetText(feedback.text)
    badge.Label:SetTextColor(feedback.r, feedback.g, feedback.b)
    badge:SetWidth(badge.Label:GetStringWidth() + 12)
  end
end

local function SetPurchaseFeedback(flow, text, r, g, b)
  local rowData = flow.rowData
  if not rowData then
    return
  end
  rowData.purchaseFeedback = text and { text = text, r = r or 1, g = g or 1, b = b or 1 } or nil
  local row = purchaseFeedbackFrames[rowData]
  if row and row.rowData == rowData then
    row:UpdatePurchaseFeedback()
  end
end

local function ResetRowAutoBuyFlags(rowData)
  if not rowData then
    return
  end

  rowData.purchased = nil
  rowData.preventedPurchase = nil
  rowData.buying = nil
  rowData.processing = nil
  rowData.denied = nil
end

function ResetAutoBuyFlowState()
  if purchasing then
    C_AuctionHouse.CancelCommoditiesPurchase()
    ResetRowAutoBuyFlags(purchasing.rowData)
    SetPurchaseFeedback(purchasing)
  end

  if toretry then
    ResetRowAutoBuyFlags(toretry.rowData)
    SetPurchaseFeedback(toretry)
  end

  purchasing = nil
  toretry = nil
end

function PurchaseCommodity(rowData, itemID, quantity, price)
  local allowed = Auctionator.Shopping.IsCapitalVendorPurchaseAllowed
  if allowed and not allowed(itemID, price * quantity, quantity, true) then
    return false
  end
  local itemName, itemLink = C_Item.GetItemInfo(itemID)

  fprint('=====================================')
  fprint('STARTING PURCHASE', itemLink, 'x'..quantity)

  if purchasing then
    fprint('ALREADY PURCHASING')
    return false
  end

  -- Only set purchased to true if we successfully start the purchase
  local flowData = {
    rowData = rowData,
    itemID = itemID,
    quantity = quantity,
    unitPrice = price,
    totalPrice = price * quantity
  }

  StartOneClickFlow(flowData)

  return true
end

function StartOneClickFlow(data)
  local allowed = Auctionator.Shopping.IsCapitalVendorPurchaseAllowed
  if allowed and not allowed(data.itemID, data.unitPrice * data.quantity, data.quantity, true) then
    toretry = nil
    return
  end
  purchasing = {
    rowData = data.rowData,
    itemID = data.itemID,
    quantity = data.quantity,
    unitPrice = data.unitPrice,
    totalPrice = data.totalPrice
  }

  toretry = nil

  fprint('unitPrice', Auctionator.Utilities.CreatePaddedMoneyString(purchasing.unitPrice))
  fprint('totalPrice', Auctionator.Utilities.CreatePaddedMoneyString(purchasing.totalPrice))

  SetPurchaseFeedback(purchasing, "Starting...")

  C_AuctionHouse.StartCommoditiesPurchase(purchasing.itemID, purchasing.quantity)
end

local function BroadcastCommodityAutoBuyResult(eventName, itemID, quantity)
  Auctionator.EventBus
    :RegisterSource(BroadcastCommodityAutoBuyResult, "ShoppingResultsRowAutoBuy")
    :Fire(BroadcastCommodityAutoBuyResult, eventName, itemID, quantity)
    :UnregisterSource(BroadcastCommodityAutoBuyResult)
end

local function FailCommodityPurchase(statusText)
  if not purchasing then
    return
  end

  SetPurchaseFeedback(purchasing, statusText)

  if purchasing.rowData then
    purchasing.rowData.purchased = false
    purchasing.rowData.preventedPurchase = false
  end

  BroadcastCommodityAutoBuyResult(
    Auctionator.Shopping.Tab.Events.AutoBuyCommodityPurchaseFailed,
    purchasing.itemID,
    purchasing.quantity
  )

  purchasing = nil
end

function TryRetryPurchase()
  if toretry and not purchasing then
    fprint('RETRYING PURCHASE')
    StartOneClickFlow(toretry)
  end
end

function IsShoppingPurchaseInProgress()
  return purchasing ~= nil
end
-- ============================================================================
-- ON COMMODITY PRICE UPDATED
-- ============================================================================

local function OnCommodityPriceUpdatedEvent(self, event, newUnitPrice, newTotalPrice)
  fprint('---------------')
  fprint('OnCommodityPriceUpdatedEvent', event)

  if not purchasing then
    fprint('... not purchasing')
    return
  end

  local allowed = Auctionator.Shopping.IsCapitalVendorPurchaseAllowed
  if allowed and (not allowed(purchasing.itemID, newTotalPrice, purchasing.quantity, true)
      or not allowed(purchasing.itemID, newUnitPrice, 1, true)) then
    C_AuctionHouse.CancelCommoditiesPurchase()
    FailCommodityPurchase("NPC price")
    return
  end

  local diffUnit = newUnitPrice - purchasing.unitPrice
  local diffTotal = newTotalPrice - purchasing.totalPrice
  local prDiff = diffUnit / purchasing.unitPrice * 100

  fprint('prDiff', prDiff)

  local dsDiff = string.format("%.1f%%", prDiff)
  if prDiff > 0 then
    dsDiff = '+'..dsDiff
  end

  fprint('dsDiff', dsDiff)

  if prDiff > 5 then
    fprint('newTotalPrice', Auctionator.Utilities.CreatePaddedMoneyString(newTotalPrice))
    fprint('diffTotal', Auctionator.Utilities.CreatePaddedMoneyString(diffTotal))

    fprint('CANCELLING PURCHASE')
    SetPurchaseFeedback(purchasing, dsDiff, 1, 176/255, 0)

    C_AuctionHouse.CancelCommoditiesPurchase()

    -- Mark this row as prevented so SmartBuy knows it was attempted but failed.
    -- Keep purchased true to avoid being treated as a normal unpurchased row by SmartBuy;
    -- manual right-click retries are allowed when preventedPurchase is true.
    if purchasing.rowData then
      purchasing.rowData.purchased = true
      purchasing.rowData.preventedPurchase = true
    end

    BroadcastCommodityAutoBuyResult(
      Auctionator.Shopping.Tab.Events.AutoBuyCommodityPurchaseFailed,
      purchasing.itemID,
      purchasing.quantity
    )

    toretry = purchasing
    purchasing = nil

    fprint('=====================================')
    return
  end

  fprint('new price is ok!')
end

local f = CreateFrame("Frame")
f:RegisterEvent("COMMODITY_PRICE_UPDATED")
f:SetScript("OnEvent", OnCommodityPriceUpdatedEvent)

-- ============================================================================
-- ON COMMODITY PRICE UNAVAILABLE
-- ============================================================================

local function OnCommodityPriceUnavailableEvent(self, event)
  fprint('---------------')
  fprint('OnCommodityPriceUnavailableEvent', event)

  if not purchasing then
    return
  end

  FailCommodityPurchase("Unavailable")

  fprint('=====================================')
end

local f = CreateFrame("Frame")
f:RegisterEvent("COMMODITY_PRICE_UNAVAILABLE")
f:SetScript("OnEvent", OnCommodityPriceUnavailableEvent)

-- ============================================================================
-- ON PURCHASE DROPPED
-- ============================================================================

local function OnPurchaseDroppedEvent(self, event)
  fprint('---------------')
  fprint('OnPurchaseDroppedEvent', event)

  if not purchasing then
    return
  end

  FailCommodityPurchase("dropped")
end

local f = CreateFrame("Frame")
f:RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
f:SetScript("OnEvent", OnPurchaseDroppedEvent)

-- ============================================================================
-- ON COMMODITY PURCHASE FAILED
-- ============================================================================

local function OnCommodityPurchaseFailedEvent(self, event)
  fprint('---------------')
  fprint('OnCommodityPurchaseFailedEvent', event)

  if not purchasing then
    return
  end

  FailCommodityPurchase("failed")
end

local f = CreateFrame("Frame")
f:RegisterEvent("COMMODITY_PURCHASE_FAILED")
f:SetScript("OnEvent", OnCommodityPurchaseFailedEvent)

-- ============================================================================
-- ON READY TO CONFIRM PURCHASE
-- ============================================================================

local function OnReadyToConfirmPurchaseEvent(self, event)
  fprint('---------------')
  fprint('OnReadyToConfirmPurchaseEvent', event)

  if not purchasing then
    return
  end

  SetPurchaseFeedback(purchasing, "Confirming...")
  C_AuctionHouse.ConfirmCommoditiesPurchase(purchasing.itemID, purchasing.quantity)
end

local f = CreateFrame("Frame")
f:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
f:SetScript("OnEvent", OnReadyToConfirmPurchaseEvent)

-- ============================================================================
-- ON COMMODITY PURCHASE SUCCEEDED
-- ============================================================================

local function OnPurchaseCompletedEvent(self, event)
  fprint('---------------')
  fprint('OnPurchaseCompletedEvent', event)

  if not purchasing then
    return
  end

  SetPurchaseFeedback(purchasing, "Purchased", 139/255, 195/255, 74/255)

  -- Keep purchased flag as true to prevent further purchases on this row
  -- (User should move to next row after successful purchase)
  if purchasing.rowData then
    -- Ensure purchased is explicitly set to true
    purchasing.rowData.purchased = true
    purchasing.rowData.preventedPurchase = false
  end

  BroadcastCommodityAutoBuyResult(
    Auctionator.Shopping.Tab.Events.AutoBuyCommodityPurchaseSucceeded,
    purchasing.itemID,
    purchasing.quantity
  )

  purchasing = nil

  fprint('=====================================')
end

local f = CreateFrame("Frame")
f:RegisterEvent("AUCTION_HOUSE_PURCHASE_COMPLETED")
f:SetScript("OnEvent", OnPurchaseCompletedEvent)

-- ============================================================================
-- ON CLICK
-- ============================================================================

function AuctionatorShoppingResultsRowMixin:OnClick(button, ...)
  Auctionator.Debug.Message("AuctionatorShoppingResultsRowMixin:OnClick()")

  if IsModifiedClick("DRESSUP") then
    AuctionHouseBrowseResultsFrameMixin.OnBrowseResultSelected({}, self.rowData)

  elseif button == "RightButton" then
    if C_AuctionHouse.GetItemKeyInfo(self.rowData.itemKey) then
      local itemKeyInfo = C_AuctionHouse.GetItemKeyInfo(self.rowData.itemKey)
      local quantity = self.rowData.purchaseQuantity or 1
      if itemKeyInfo.isCommodity then

        -- Prevent right-clicks only for completed purchases.
        -- Rows marked as preventedPurchase should be retryable.
        if self.rowData.purchased and not self.rowData.preventedPurchase then
          fprint('Row already purchased, skipping')
          return
        end

        -- Prevent right-clicks if another purchase is currently in progress
        if purchasing then
          fprint('Purchase already in progress')
          return
        end

        PurchaseCommodity(self.rowData, self.rowData.itemKey.itemID, quantity, self.rowData.minPrice)

        return
      end
    end

    Auctionator.EventBus
      :RegisterSource(self, "ShoppingResultsRowMixin")
      :Fire(self, Auctionator.Shopping.Tab.Events.ShowHistoricalPrices, self.rowData)
      :UnregisterSource(self)

  elseif IsShiftKeyDown() then
    Auctionator.EventBus
      :RegisterSource(self, "ShoppingResultsRowMixin")
      :Fire(self, Auctionator.Shopping.Tab.Events.UpdateSearchTerm, self.rowData.plainItemName)
      :UnregisterSource(self)
  else
    AuctionatorResultsRowTemplateMixin.OnClick(self, button, ...)

    if C_AuctionHouse.GetItemKeyInfo(self.rowData.itemKey) then
      local itemKeyInfo = C_AuctionHouse.GetItemKeyInfo(self.rowData.itemKey)
      if itemKeyInfo.isCommodity then
        Auctionator.EventBus
          :RegisterSource(self, "ShoppingResultsRowMixin")
          :Fire(self, Auctionator.Buying.Events.ShowCommodityBuy, self.rowData, itemKeyInfo)
          :UnregisterSource(self)
      else
        Auctionator.EventBus
          :RegisterSource(self, "ShoppingResultsRowMixin")
          :Fire(self, Auctionator.Buying.Events.ShowItemBuy, self.rowData, itemKeyInfo)
          :UnregisterSource(self)
      end
      Auctionator.EventBus
        :RegisterSource(self, "ShoppingResultsRowMixin")
        :Fire(self, Auctionator.Shopping.Tab.Events.BuyScreenShown)
        :UnregisterSource(self)
    end
  end
end

function AuctionatorShoppingResultsRowMixin:Populate(rowData, dataIndex)
  -- Call parent Populate to set rowData and dataIndex
  AuctionatorResultsRowTemplateMixin.Populate(self, rowData, dataIndex)
  if rowData then
    purchaseFeedbackFrames[rowData] = self
  end
  self:UpdatePurchaseFeedback()
  ApplyRowGearQualityOverlay(self, rowData and rowData.gearQualityTier)

  -- Reset all cell colors to white when row is recycled/reused
  -- This ensures colors from previous purchases don't carry over
  if self.cells then
    for _, cell in ipairs(self.cells) do
      if cell.text then
        -- Reset to white text color
        cell.text:SetTextColor(1, 1, 1, 1)
      end
    end
  end
end
