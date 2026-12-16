AuctionatorShoppingPriceCellTemplateMixin = CreateFromMixins(AuctionatorStringCellTemplateMixin)

local RIGHT_PADDING = 8

function AuctionatorShoppingPriceCellTemplateMixin:SetMoneyLayout(isMoney)
  if self.moneyLayout == isMoney then
    return
  end
  self.moneyLayout = isMoney
  self.text:ClearAllPoints()
  if isMoney then
    self.text:SetJustifyH("RIGHT")
    self.text:SetPoint("TOPLEFT")
    self.text:SetPoint("BOTTOMRIGHT", -RIGHT_PADDING, 0)
  else
    self.text:SetJustifyH("LEFT")
    self.text:SetAllPoints(self)
  end
end

function AuctionatorShoppingPriceCellTemplateMixin:Init(columnName, isValueColumn)
  AuctionatorStringCellTemplateMixin.Init(self, columnName)
  -- The base initializer resets alignment even when the cell is reused.
  self.moneyLayout = nil
  self.isValueColumn = isValueColumn
  self:SetMoneyLayout(not isValueColumn)
end

function AuctionatorShoppingPriceCellTemplateMixin:Populate(rowData, index)
  AuctionatorCellMixin.Populate(self, rowData, index)

  local amount = rowData[self.columnName]
  if self.isValueColumn then
    local profit = rowData.vendorProfit
    self:SetMoneyLayout(profit ~= nil)
    if profit == nil then
      self.text:SetText(amount)
      return
    end
    amount = profit
  end
  if amount ~= nil then
    local sign = amount < 0 and "-" or ""
    local text = sign .. Auctionator.Utilities.CreatePaddedMoneyString(math.abs(amount), false, false, true)
    local getVendorPrice = Auctionator.Shopping.GetCapitalVendorPrice
    local itemID = rowData.itemKey and rowData.itemKey.itemID
    local vendorPrice = not self.isValueColumn and getVendorPrice and itemID and getVendorPrice(itemID)
    if vendorPrice and vendorPrice > 0 then
      local color = amount < vendorPrice and "ff40ff40"
        or amount >= vendorPrice * 1.5 and "ffc060ff"
        or amount >= vendorPrice * 1.25 and "ffff4040"
        or "ffff8c00"
      text = "|c" .. color .. text .. "|r"
    end
    self.text:SetText(text)
  else
    self.text:SetText("")
  end
end
