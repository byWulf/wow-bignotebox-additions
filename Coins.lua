-- {money:12g45s6c}, {money:12g 45s}, {money:-3s}, {money:12.45} (gold)

local _, ns = ...
if not ns.AM then return end

local COINS = {
    { "g", 10000, "ffd700", "Gold" },
    { "s", 100, "c7c7cf", "Silver" },
    { "c", 1, "eda55f", "Copper" },
}
local NBSP = "\194\160"   -- an amount is never broken over two lines

-- -> copper, or nil when it is not an amount
function ns.ParseMoney(text)
    local sign, rest = text:lower():gsub("%s", ""):match("^([+-]?)(.+)$")
    if not rest then return nil end
    local copper
    local gold = rest:match("^(%d+[.,]%d+)g?$") or rest:match("^%d+$")
    if gold then
        copper = math.floor(tonumber((gold:gsub(",", "."))) * 10000 + 0.5)
    else
        copper = 0
        local left = rest
        for _, coin in ipairs(COINS) do
            local n, after = left:match("^(%d+)" .. coin[1] .. "(.*)$")
            if n then copper, left = copper + tonumber(n) * coin[2], after end
        end
        if left ~= "" then return nil end
    end
    return copper, sign
end

function ns.FormatMoney(copper, sign)
    local parts, left = {}, copper
    for _, coin in ipairs(COINS) do
        local n = math.floor(left / coin[2])
        left = left - n * coin[2]
        if n > 0 or (coin[1] == "c" and #parts == 0) then
            parts[#parts + 1] = string.format("|cff%s%s%s|r|TInterface\\MoneyFrame\\UI-%sIcon:0:0:2:0|t",
                coin[3], #parts == 0 and sign or "", BreakUpLargeNumbers and BreakUpLargeNumbers(n) or n, coin[4])
        end
    end
    return table.concat(parts, NBSP)
end

function ns.RenderCoins(text)
    if not text:find("{money:", 1, true) then return text end
    return (text:gsub("{money:([^{}]+)}", function(amount)
        local copper, sign = ns.ParseMoney(amount)
        return copper and ns.FormatMoney(copper, sign) or nil
    end))
end
