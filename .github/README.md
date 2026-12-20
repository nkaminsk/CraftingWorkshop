# Crafting Workshop – Profit & Gathering

Crafting Workshop is an open-source addon for WoW Forever. Rank recipes by estimated profit after material costs and auction fees, plan a batch and find the ingredients you need. The interface is in English.

**[Download CraftingWorkshop.zip](https://github.com/nkaminsk/CraftingWorkshop/releases/latest/download/CraftingWorkshop.zip)** · [Screenshot tour](https://nkaminsk.dev/crafting-workshop/) · [Full guide](https://github.com/nkaminsk/CraftingWorkshop/blob/main/README.txt) · [Release notes](https://github.com/nkaminsk/CraftingWorkshop/releases)

[![Opportunities shows the estimated profit on a Greater Mageblood Elixir alongside the reagents and tracker. UI preview with sample data.](https://nkaminsk.dev/crafting-workshop/opportunities.png)](https://nkaminsk.dev/crafting-workshop/)

## Install in WoW Forever

1. Exit WoW. In Battle.net select WoW Forever and choose **Show in Explorer**.
2. Open the [addon ZIP](https://github.com/nkaminsk/CraftingWorkshop/releases/latest/download/CraftingWorkshop.zip). Drag its **CraftingWorkshop** folder into `_forever_\Interface\AddOns`. GitHub's automatic source archives have a different folder layout.
3. Check that `_forever_\Interface\AddOns\CraftingWorkshop\CraftingWorkshop.toc` exists. Start WoW and enable the addon at character selection.

## Try a craft

Open each profession once, then click **Workshop Scan** at an auctioneer. Type `/cwork` to watch estimates update as prices arrive. If you stop early, Workshop keeps the prices it received. Finish a scan to refresh the whole market.

**Craft or sell?** In **Opportunities**, choose **Bags + bank** to see what you can make now. **Buy missing** compares finishing one craft with selling the materials you own. The higher payout appears under **Net gold**. If selling wins, select the reagent to see the quantities and after-fee payouts. **Sell +50s** means selling those materials would leave you with 50 silver more. Workshop recalculates as your inventory changes.

**Is today's price unusual?** Hover over a recipe or material icon in Workshop to compare its latest asking price with the last 14 days. After two complete scans, a graph shows how prices moved. The low and high include the weekday and time. Gaps mark scans with no listing. Your character keeps separate histories for faction and Blackwater auctions.

- **Opportunities** compares the sale value of every item a craft makes against the materials and auction cut. Hover over reagents in your bags to see auction prices. With chat open, Shift-click a Workshop item icon to insert its link.
- **Crafting Plan** calculates batch totals and intermediate steps across professions. The floating tracker updates as you collect materials.
- **Gathering** covers all 519 crafting reagents. Choose **Sort by → Profession** to browse 12 professions with yours first. Try `/cwork herbs Black Lotus` to see direct nodes and bonus drops, `/cwork gather Heart of the Wild` for creatures and zones, or `/cwork vendor vial` to find vendors.

In **Professions**, select a recipe and click **Track in plan**. Workshop can show learned and unlearned recipes together, with skill-up estimates below 300 and auction prices per finished item. Use **Filter → Recipes** to narrow the list or `/cwork rows off` to restore the default list.

Workshop works on its own. If installed, ForeverRecipes manages the profession list, TomTom handles waypoints and Auctionator can supply faction auction prices when Workshop has no recent scan.

Workshop uses saved auction prices for up to 14 days. An amber age means the scan is at least 24 hours old. Check available quantities and current prices before spending gold. See the [guide](https://github.com/nkaminsk/CraftingWorkshop/blob/main/README.txt) for setup and limits.

## Feedback and testing

[Report a problem](https://github.com/nkaminsk/CraftingWorkshop/issues) with your WoW Forever build, addon version, profession, recipe and steps to reproduce it. Remove personal information from screenshots and logs.

The [tests](https://github.com/nkaminsk/CraftingWorkshop/tree/main/tests) simulate the client in Lua 5.1. Run one from the repository root with `lua tests/verify.lua ./`. To test the installable package, use Python 3 with [Lupa](https://pypi.org/project/lupa/) installed and run `python tools/package.py ../dist`. The command reads the game's file manifest, extracts a clean copy and runs every suite before replacing `../dist/CraftingWorkshop.zip`.

## License

The [MIT License](https://github.com/nkaminsk/CraftingWorkshop/blob/main/LICENSE) covers Crafting Workshop’s original code. It excludes artwork and imported datasets.
