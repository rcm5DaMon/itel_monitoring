-- ITEL monitoring - import query (Power BI "import mode" style).
-- scripts/refresh.py runs it once and writes data/itel.json. Returns ONE row, ONE column `j` (compact JSON).
-- Store universe = active Multibrand stores in sales_b2c.master_store_r5 (no depots), plus any other site that sold or holds ITEL.
-- Sales = sales_vs_stock line 'sales' (completed days) + today's PAID orders from sales_daily when newer.
-- Payment = payment_type + bank_name per line in sales_all_retail (primary method of the order; blank = not tagged yet).
WITH p AS (SELECT DATE '@@START@@' AS s),

ms AS (
  SELECT site_code AS site, Store_Name AS name, LOB AS lob, TSH AS tsh,
         IF(STORE_LOCATION = '3RUKO', 'Ruko', 'Mall + TC') AS loc, CHANNEL AS ch
  FROM `e-smart-433113.sales_b2c.master_store_r5`
  WHERE STATUS = 'Active' AND BU_CATEGORY = '1MULTIBRAND' AND STORE_LOCATION != '4DEPO'
),

svs AS (
  SELECT order_date AS d, line, site_code AS site, store_name, lob, tsh, business_unit AS bu,
         IFNULL(NULLIF(Model_Type, ''), 'OTHER') AS model, SUM_quantity AS q
  FROM `e-smart-433113.region_data.sales_vs_stock`
  WHERE UPPER(brandname) = 'ITEL' AND Product_Category = 'Device'
),
asof AS (SELECT MAX(order_date) AS sales_asof FROM `e-smart-433113.region_data.sales_vs_stock` WHERE line = 'sales'),
stk_date AS (SELECT MAX(d) AS stock_date FROM svs WHERE line = 'stock'),

sales AS (SELECT d, site, model, SUM(q) q FROM svs, p WHERE line = 'sales' AND d >= p.s GROUP BY ALL),
stk AS (SELECT site, model, SUM(q) q FROM svs, stk_date WHERE line = 'stock' AND d = stk_date.stock_date GROUP BY ALL HAVING q != 0),
dc AS (SELECT site, ANY_VALUE(store_name) name, model, SUM(q) q FROM svs, stk_date
       WHERE line = 'stock_dc' AND d = stk_date.stock_date GROUP BY site, model HAVING q != 0),

-- other sites (not in the universe) that sold or hold ITEL
oth AS (
  SELECT site, ARRAY_AGG(STRUCT(store_name, lob, tsh) ORDER BY d DESC LIMIT 1)[OFFSET(0)] AS s
  FROM svs WHERE line IN ('sales', 'stock') AND site NOT IN (SELECT site FROM ms) GROUP BY site
),

today0 AS (
  SELECT PARSE_DATE('%Y/%m/%d', sd.`Date`) AS d, sd.`Site Code` AS site, IFNULL(sd.model_type, 'OTHER') AS model,
         SUM(sd.Quantity) q, MAX(sd.`Time`) t
  FROM `e-smart-433113.region_data.sales_daily` sd
  WHERE UPPER(sd.brandname) = 'ITEL' AND sd.product_category = 'Device' AND sd.`Order Status` = 'PAID'
  GROUP BY ALL
),
pay AS (
  SELECT order_date AS d, site_code AS site, IFNULL(NULLIF(Model_Type, ''), 'OTHER') AS model,
         IFNULL(NULLIF(payment_type, ''), 'NOT TAGGED YET') AS pt, IFNULL(NULLIF(bank_name, ''), '-') AS bank,
         SUM(quantity) q, SUM(total_nett_amount_with_tax) v
  FROM `e-smart-433113.region_data.sales_all_retail`, p
  WHERE UPPER(brandname) = 'ITEL' AND Product_Category = 'Device' AND order_date >= p.s
  GROUP BY ALL
),

today AS (SELECT t.* FROM today0 t, asof WHERE t.d > asof.sales_asof
          AND (t.site IN (SELECT site FROM ms) OR t.site IN (SELECT site FROM oth)))

SELECT TO_JSON_STRING(STRUCT(
  (SELECT CAST(s AS STRING) FROM p) AS period_start,
  (SELECT CAST(sales_asof AS STRING) FROM asof) AS sales_asof,
  (SELECT CAST(stock_date AS STRING) FROM stk_date) AS stock_date,
  (SELECT CAST(MAX(d) AS STRING) FROM today) AS today_date,
  (SELECT MAX(t) FROM today) AS today_last_time,
  CAST(DATETIME(CURRENT_TIMESTAMP(), 'Asia/Jakarta') AS STRING) AS refreshed_at,
  ARRAY(SELECT CONCAT(site, '|', IFNULL(name, ''), '|', IFNULL(lob, ''), '|', IFNULL(tsh, ''), '|', loc, '|', IFNULL(ch, ''), '|A') FROM ms ORDER BY lob, tsh, loc, name) AS stores,
  ARRAY(SELECT CONCAT(site, '|', IFNULL(s.store_name, ''), '|', IFNULL(s.lob, ''), '|', IFNULL(s.tsh, ''), '|Other||O') FROM oth) AS others,
  ARRAY(SELECT CONCAT(CAST(d AS STRING), '|', site, '|', model, '|', CAST(q AS STRING)) FROM sales WHERE q != 0 ORDER BY d) AS sales,
  ARRAY(SELECT CONCAT(site, '|', model, '|', CAST(q AS STRING)) FROM stk) AS stock,
  ARRAY(SELECT CONCAT(site, '|', IFNULL(name, ''), '|', model, '|', CAST(q AS STRING)) FROM dc) AS dc,
  ARRAY(SELECT CONCAT(site, '|', model, '|', CAST(CAST(SUM(q) AS INT64) AS STRING)) FROM today GROUP BY site, model) AS today,
  ARRAY(SELECT CONCAT(CAST(d AS STRING), '|', site, '|', model, '|', pt, '|', bank, '|', CAST(q AS STRING), '|', CAST(v AS STRING)) FROM pay WHERE q != 0 ORDER BY d) AS pay
)) AS j
