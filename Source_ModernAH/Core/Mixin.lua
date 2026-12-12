AuctionatorAHFrameMixin = {}

local function InitializeIncrementalScanFrame()
  local frame
  if Auctionator.State.IncrementalScanFrameRef == nil then
    frame = CreateFrame(
      "FRAME",
      "AuctionatorIncrementalScanFrame",
      AuctionHouseFrame,
      "AuctionatorIncrementalScanFrameTemplate"
    )

    Auctionator.State.IncrementalScanFrameRef = frame
  else
    frame = Auctionator.State.IncrementalScanFrameRef
  end

  if not Auctionator.Config.Get(Auctionator.Config.Options.REPLICATE_SCAN) and
     Auctionator.Config.Get(Auctionator.Config.Options.AUTOSCAN) and
     frame:IsAutoscanReady() then
    C_Timer.After(2, function()
      if AuctionHouseFrame:IsShown() then
        frame:InitiateScan()
      end
    end)
  end
end

local function InitializeFullScanFrame()
  local frame
  if Auctionator.State.FullScanFrameRef == nil then
    frame = CreateFrame(
      "FRAME",
      "AuctionatorFullScanFrame",
      AuctionHouseFrame,
      "AuctionatorFullScanFrameTemplate"
    )

    Auctionator.State.FullScanFrameRef = frame
  else
    frame = Auctionator.State.FullScanFrameRef
  end

  if Auctionator.Config.Get(Auctionator.Config.Options.REPLICATE_SCAN) and
     Auctionator.Config.Get(Auctionator.Config.Options.AUTOSCAN) and
     frame:IsAutoscanReady() then
    frame:InitiateScan()
  end
end

local function InitializeAuctionHouseTabs()
  if Auctionator.State.TabFrameRef == nil then
    Auctionator.State.TabFrameRef = CreateFrame(
      "Frame",
      "AuctionatorAHTabsContainer",
      AuctionHouseFrame,
      "AuctionatorAHTabsContainerTemplate"
    )
  end
end

local function InitializeBuyItemFrame()
  if Auctionator.State.BuyItemFrameRef == nil then
    Auctionator.State.BuyItemFrameRef = CreateFrame(
      "Frame",
      "AuctionatorBuyItemFrame",
      AuctionatorShoppingFrame,
      "AuctionatorBuyItemFrameTemplate"
    )
  end
end

local function InitializeBuyCommodityFrame()
  if Auctionator.State.BuyCommodityFrameRef == nil then
    Auctionator.State.BuyCommodityFrameRef = CreateFrame(
      "Frame",
      "AuctionatorBuyCommodityFrame",
      AuctionatorShoppingFrame,
      "AuctionatorBuyCommodityFrameTemplate"
    )
  end
end

local setupSearchCategories = false
local function InitializeSearchCategories()
  if setupSearchCategories then
    return
  end

  Auctionator.Search.InitializeCategories()

  setupSearchCategories = true
end

local function IsLastScanOlderThanTwoHours()
  local state = Auctionator.SavedState or {}
  if state.TimeOfLastCompletedScan == nil then
    state.TimeOfLastCompletedScan = math.max(state.TimeOfLastBrowseScan or 0, state.TimeOfLastReplicateScan or 0)
  end
  return time() - state.TimeOfLastCompletedScan > 2 * 60 * 60
end

local function ShowDefaultTab(showScanTab)
  local tabs = AuctionatorAHTabsContainer.Tabs
  local chosenTab = showScanTab and _G.AuctionatorTabs_Auctionator
    or tabs[Auctionator.Config.Get(Auctionator.Config.Options.DEFAULT_TAB)]

  if chosenTab then
    chosenTab:Click()
  end
end

function AuctionatorAHFrameMixin:OnLoad()
  FrameUtil.RegisterFrameForEvents(self, {
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
    "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
  })
end

function AuctionatorAHFrameMixin:OnShow()
  if self.pendingScanTabOverride == nil then
    self.pendingScanTabOverride = IsLastScanOlderThanTwoHours()
  end
  InitializeIncrementalScanFrame()
  InitializeFullScanFrame()
  InitializeSearchCategories()

  -- Workaround for TSM breaking the frame positioning when they "hide" the AH
  -- window by scaling it to be really small
  -- This way we only initialize our frames, and all the button positions when
  -- the UI is visible and positioned as expected.
  if AuctionHouseFrame:GetScale() < 0.5 then
    self:SetScript("OnUpdate", self.OnShow)
    return
  else
    self:SetScript("OnUpdate", nil)
  end

  Auctionator.Debug.Message("AuctionatorAHFrameMixin:OnShow()")

  InitializeAuctionHouseTabs()
  InitializeBuyItemFrame()
  InitializeBuyCommodityFrame()

  if Auctionator.Shopping.GenerateSuggestions then
    Auctionator.Shopping.GenerateSuggestions(true)
  end

  local showScanTab = self.pendingScanTabOverride
  self.pendingScanTabOverride = nil
  ShowDefaultTab(showScanTab)

  C_Timer.After(0, function()
    ShowDefaultTab(showScanTab)
  end)
end

function AuctionatorAHFrameMixin:OnEvent(eventName, ...)
  local paneType = ...
  if eventName == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and paneType == Enum.PlayerInteractionType.Auctioneer then
    self:Show()
  elseif eventName == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and paneType == Enum.PlayerInteractionType.Auctioneer then
    self.pendingScanTabOverride = nil
    self:Hide()
  end
end
