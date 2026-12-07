import json
from pathlib import Path

root = Path(__file__).resolve().parent
vendors = json.loads((root / "vendors.json").read_text(encoding="utf-8-sig"))["vendors"]
cities = {"Stormwind City", "Ironforge", "Darnassus", "Orgrimmar", "Thunder Bluff", "Undercity"}
prices = {}
for vendor in vendors.values():
    side = vendor.get("side")
    if vendor.get("zone") not in cities or side not in ("Alliance", "Horde"):
        continue
    for item, offer in vendor.get("sells", {}).items():
        price, quantity = offer.get("p"), offer.get("n", 1)
        if (not isinstance(price, (int, float)) or price <= 0
                or not isinstance(quantity, (int, float)) or quantity <= 0
                or offer.get("lim") or offer.get("c")):
            continue
        key = (int(item), side)
        unit_price = price / quantity
        prices[key] = min(prices.get(key, unit_price), unit_price)

output = root / "CapitalVendors.lua"
existing = output.read_text(encoding="utf-8")
marker = "\nfunction Auctionator.Shopping.GetCapitalVendorPrice(itemID)"
if marker not in existing:
    raise ValueError("Capital vendor helper functions are missing")
helpers = marker + existing.split(marker, 1)[1]
lines = ["-- Generated from Source_Forever/vendors.json; prices are copper per item.", "local prices = {"]
for item in sorted({key[0] for key in prices}):
    alliance = prices.get((item, "Alliance"))
    horde = prices.get((item, "Horde"))
    a = format(alliance, ".12g") if alliance is not None else "nil"
    h = format(horde, ".12g") if horde is not None else "nil"
    lines.append(f"  [{item}] = {{{a}, {h}}},")
lines.append("}")
output.write_text("\n".join(lines) + "\n" + helpers, encoding="utf-8", newline="")
