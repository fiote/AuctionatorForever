AuctionatorConfigUpgradeFrameMixin = CreateFromMixins(AuctionatorPanelConfigMixin)

function AuctionatorConfigUpgradeFrameMixin:OnLoad()
  self.name = AUCTIONATOR_L_CONFIG_UPGRADE_CATEGORY
  self.parent = AUCTIONATOR_L_AUCTIONATOR
  self:SetupPanel()

  local slider = CreateFrame("Slider", "AuctionatorUpgradeMinimumSlider", self, "OptionsSliderTemplate")
  slider:SetPoint("TOPLEFT", self.TitleArea, "BOTTOMLEFT", 30, -50)
  slider:SetSize(240, 20)
  slider:SetMinMaxValues(0, 100)
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)
  _G[slider:GetName() .. "Low"]:SetText("0%")
  _G[slider:GetName() .. "High"]:SetText("100%")
  local label = slider:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("BOTTOMLEFT", slider, "TOPLEFT", 0, 10)
  slider:SetScript("OnValueChanged", function(_, value)
    value = math.floor(value + 0.5)
    label:SetText(AUCTIONATOR_L_CONFIG_UPGRADE_MINIMUM .. ": " .. value .. "%")
    if not self.loadingSettings then
      Auctionator.Shopping.SetMinimumGearUpgrade(value)
    end
  end)
  self.MinimumUpgrade = slider
  self.MinimumUpgradeLabel = label
  Auctionator.RegisterFontRoot(slider)
end

function AuctionatorConfigUpgradeFrameMixin:ShowSettings()
  local value = Auctionator.Shopping.GetMinimumGearUpgrade()
  self.loadingSettings = true
  self.MinimumUpgrade:SetValue(value)
  self.MinimumUpgradeLabel:SetText(AUCTIONATOR_L_CONFIG_UPGRADE_MINIMUM .. ": " .. value .. "%")
  self.loadingSettings = false
end

function AuctionatorConfigUpgradeFrameMixin:Save()
end

function AuctionatorConfigUpgradeFrameMixin:Cancel()
end
