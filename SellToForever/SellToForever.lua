local homeMarket, hookedDatabase
local frame = CreateFrame("Frame")
frame:RegisterEvent("AUCTION_HOUSE_SHOW")
frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
frame:SetScript("OnEvent", function(_, event)
    local faction = UnitFactionGroup("player")
    homeMarket = event == "AUCTION_HOUSE_SHOW"
        and (faction == "Alliance" or faction == "Horde")
        and UnitFactionGroup("npc") == faction
    if not homeMarket then return end

    if not SellToForeverPrices or SellToForeverPrices.faction ~= faction then
        SellToForeverPrices = { faction = faction, items = {} }
    end

    local db = Auctionator and Auctionator.Database
    if not db or not db.SetPrice or db == hookedDatabase then return end
    hookedDatabase = db
    hooksecurefunc(db, "SetPrice", function(self, key, price)
        if homeMarket and self == hookedDatabase and price and price > 0 then
            SellToForeverPrices.items[key] = { price, time() }
        end
    end)
end)

local function auctionPrice(link)
    local cache = SellToForeverPrices
    if Auctionator and Auctionator.Utilities and cache and cache.faction == UnitFactionGroup("player") then
        local quote
        Auctionator.Utilities.DBKeyFromLink(link, function(keys)
            quote = cache.items[keys[1]]
        end)
        if quote and time() - quote[2] < 2 * 86400 then return quote[1] end
    end

    if TSM_API and TSM_API.ToItemString and TSM_API.GetCustomPriceValue then
        local item = TSM_API.ToItemString(link)
        if item then return TSM_API.GetCustomPriceValue("DBMinBuyout", item) end
    end
end

local function cannotAuction(data, bindType)
    if bindType == 1 or bindType == 4 then return true end
    for _, line in ipairs(data.lines or {}) do
        local label = line.leftText
        if label and (label == ITEM_SOULBOUND or label == ITEM_ACCOUNTBOUND
            or label == ITEM_BNETACCOUNTBOUND or label == ITEM_CONJURED) then
            return true
        end
    end
end

local function recommendation(tooltip, data)
    if tooltip.IsTooltipType and not tooltip:IsTooltipType(Enum.TooltipDataType.Item) then return end
    if tooltip.GetPrimaryTooltipData and tooltip:GetPrimaryTooltipData() ~= data then return end
    local _, link = TooltipUtil.GetDisplayedItem(tooltip)
    if not link then return end
    local maxStack, _, _, vendor, _, _, bindType = select(8, C_Item.GetItemInfo(link))
    if maxStack == 1 then
        for _, line in ipairs(data.lines or {}) do
            if line.type == Enum.TooltipDataLineType.SellPrice and line.price then
                vendor = line.price
                break
            end
        end
    end
    if not vendor then return end

    local destination, price = "vendor", vendor
    if not cannotAuction(data, bindType) then
        local buyout = auctionPrice(link)
        if buyout and buyout - math.floor(buyout / 20) > vendor then
            destination, price = "AH", buyout
        end
    end
    if price > 0 then
        return "|TInterface\\MoneyFrame\\UI-GoldIcon:12|t Sell to " .. destination
            .. " for " .. C_CurrencyInfo.GetCoinTextureString(price)
    end
end

local recommendations = setmetatable({}, { __mode = "k" })

TooltipDataProcessor.AddTooltipPreCall(Enum.TooltipDataType.Item, function(tooltip, data)
    recommendations[tooltip:GetProcessingTooltipInfo()] = recommendation(tooltip, data)
end)

TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.SellPrice, function(tooltip)
    return recommendations[tooltip:GetProcessingTooltipInfo()] ~= nil
end)

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip)
    local info = tooltip:GetProcessingTooltipInfo()
    local text = recommendations[info]
    if text then
        tooltip:AddLine(text, 1, 1, 1)
        recommendations[info] = nil
    end
end)
