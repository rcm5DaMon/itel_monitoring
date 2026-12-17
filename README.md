# ITEL Monitoring · Region 5

Static web dashboard on GitHub Pages using **import mode** like Power BI: one BigQuery query pulls a small
extract (`data/itel.json`). Every filter, sort and hover then runs in the browser at **zero BigQuery cost**.

| File | What it is |
|---|---|
| `index.html` | The dashboard (no external libraries) |
| `sql/itel.sql` | The one import query |
| `scripts/refresh.py` | Dry-runs the query, runs it (capped at 2 GB) and writes `data/itel.json` |
| `data/itel.json` | The imported extract |
| `.github/workflows/refresh.yml` | Scheduled + manual "Refresh data", then the Pages deploy |

**Cost per refresh:** about 1 GB scanned (5 scheduled runs a day ≈ 5 GB/day, ~150 GB/month), inside BigQuery's 1 TB/month free tier.

## What it shows
- KPIs: units sold since 1 Dec, last day, 7-day average, stores sold / active, stores not sold yet, ITEL store stock and days cover.
- Daily sales by model (A100, A200, P80 ...), store coverage by TSH.
- LOB / TSH table: full weeks, the current week day by day, store coverage overall and Mall + TC vs Ruko, stock.
- Store table: status, stock, sales by week, last 7 days, first / last sale, days since last sale.
- Model mix: sales vs stock and days cover.
- Payment method (from `sales_all_retail`): payment type -> provider (bank / financing company) with units, share, value, average price,
  stores, Mall + TC vs Ruko; and the payment mix per LOB / TSH. Installment and Financing are kept separate.
- Filters: LOB, TSH, location (Mall + TC / Ruko), model, status, search. Tables export to Excel.

## Definitions
- **Store universe:** `sales_b2c.master_store_r5` with `STATUS = 'Active'`, `BU_CATEGORY = '1MULTIBRAND'`, `STORE_LOCATION != '4DEPO'`.
  Any other site that sells or holds ITEL is added as "Not in master".
- **Mall + TC** = `1LIFESTYLE MALL` + `2TRADE CENTER`, **Ruko** = `3RUKO`.
- **Sales:** ITEL `Product_Category = Device` in `region_data.sales_vs_stock` (`line = 'sales'`) from 1 Dec 2026, plus today's
  PAID orders from `region_data.sales_daily` when its date is after the last date in `sales_vs_stock`.
- **Stock:** latest `line = 'stock'` in `sales_vs_stock`.
- **Status:** Sold (≥ 1 unit and has stock) · Sold – out of stock · Not sold – has stock · Not sold – no stock.
- **Weeks:** Monday–Sunday, ISO week number (Wk 49 = 30 Nov–6 Dec 2026).

## Refresh
Automatic at 08:15, 12:15, 14:15, 16:15 and 17:45 WIB. Manual: click **Refresh data** on the page
(Actions -> Refresh data -> Run workflow), wait 1-2 minutes, reload (Ctrl+F5).

The refresh needs the repository secret **`GCP_SA_KEY`** (the same service-account JSON key used by `sbd_vivo`):
Settings -> Secrets and variables -> Actions -> New repository secret.

## Visibility
GitHub Pages sites are **public** unless the org has GitHub Enterprise Cloud with private Pages.
