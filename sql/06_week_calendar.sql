-- =====================================================================
-- 06_week_calendar.sql
-- 周历表 + 商品 × 周骨架（补零规则）+ 样本筛选报告。
-- 这是计算商品周度构成和需求特征（CV、ADI）之前必须先定好的"时间轴"。
--
-- 为什么不能简单地"全时段补零"：
--   1. 有两周全店停业（圣诞节 2009-12-28、2010-12-27），那两周所有商品都是 0，
--      但这不是"没人要"，而是"店没开"。记成 0 会让 ADI 和 CV 偏大。
--   2. 首尾两周不完整（首周只有 12/1–12/6，末周只到 12/9 中午），销量天然偏低。
--   3. 很多商品不是全时段在售：上架之前、下架之后的 0 不是需求为 0，而是"没在卖"。
-- 所以规则是：只在每个商品"第一次卖出的周 ~ 最后一次卖出的周"之间补零；
-- 停业周记为缺失（NULL）；首尾两周整周排除；营业天数偏少的周加标记。
--
-- 输入：data/processed/clean_transactions.parquet（02_clean.sql 生成）
-- 输出：data/processed/week_calendar.parquet       周历表：一行 = 一周
--       data/processed/product_week_panel.parquet  商品 × 周骨架：一行 = 一个商品在它在售区间内的一周
--       outputs/sample_selection.json              样本筛选报告：一行 = 一档纳入门槛
--
-- 运行：python analysis/run_sql.py sql/06_week_calendar.sql
--
-- 销量口径：quantity（去重后的主口径），和 02_clean.sql 的主分析一致；
-- 不乘 duplicate_copies（"保留重复"的版本只用于敏感性检查）。
-- 包含没有客户 ID 的销量：这里算的是商品总需求，不是构成。
-- =====================================================================


-- ---------------------------------------------------------------------
-- 可调参数
-- ---------------------------------------------------------------------
-- SET VARIABLE 是 DuckDB 的变量写法，读取用 getvariable('名字')；MySQL 对应 SET @warmup_end = ...

-- 预热期结束日（和 03_customers.sql 一致）：2009-11-30 + 26 周 = 2010-05-31
SET VARIABLE warmup_end = DATE '2010-05-31';

-- 样本门槛：预热期之后有销量的周数至少多少周
SET VARIABLE min_weeks_main = 26;
SET VARIABLE min_weeks_robust = 40;


CREATE OR REPLACE TABLE sales AS
SELECT
    *,
    -- date_trunc('week', ...) 截到所在周的周一；MySQL 写 DATE_SUB(d, INTERVAL WEEKDAY(d) DAY)
    CAST(date_trunc('week', invoice_date) AS DATE)  AS week_start,
    CAST(invoice_date AS DATE)                      AS sale_date
FROM read_parquet('data/processed/clean_transactions.parquet');


-- ---------------------------------------------------------------------
-- 第 1 步：周历表 week_calendar
-- 粒度：一行 = 一周（周一开始），2009-11-30 至 2011-12-05，共 106 周
-- ---------------------------------------------------------------------

-- 1a：列出所有的周（包括没有任何交易的停业周，否则停业周会直接"消失"）
-- generate_series(起点, 终点, 步长) 是 DuckDB 的表函数，包含终点，生成一串连续的值。
-- MySQL 没有这个函数，要用递归 CTE（WITH RECURSIVE）一周一周加出来。
CREATE OR REPLACE TABLE all_weeks AS
SELECT
    CAST(generate_series AS DATE) AS week_start
FROM generate_series(
    CAST((SELECT MIN(week_start) FROM sales) AS TIMESTAMP),
    CAST((SELECT MAX(week_start) FROM sales) AS TIMESTAMP),
    INTERVAL 7 DAY
);

-- 1b：每周有交易的天数（用清洗后的全部数据，包括没有客户 ID 的）
-- LEFT JOIN：没有交易的周也保留，交易天数记为 0
CREATE OR REPLACE TABLE week_trading_days AS
SELECT
    weeks.week_start,
    COUNT(DISTINCT sales.sale_date) AS n_trading_days
FROM all_weeks AS weeks
LEFT JOIN sales
    ON sales.week_start = weeks.week_start
GROUP BY weeks.week_start;

-- 1c：这家店"正常一周营业几天"——用数据定，取非首尾周、非停业周里最常见的营业天数（众数）
-- 数据里每周基本是周一到周五 + 周日营业、周六不营业（两年只有 1 个周六有交易），众数是 6 天。
-- mode() 是 DuckDB 的众数聚合函数，MySQL 没有，要 GROUP BY 计数后取最大。
CREATE OR REPLACE TABLE normal_trading_days AS
SELECT
    mode(n_trading_days) AS normal_days
FROM week_trading_days
WHERE n_trading_days > 0
  AND week_start > (SELECT MIN(week_start) FROM all_weeks)
  AND week_start < (SELECT MAX(week_start) FROM all_weeks);

-- 1d：周历表
-- is_edge_week     首周（2009-11-30，只有 12/1–12/6）和末周（2011-12-05，只到 12/9 中午），整周排除
-- is_store_closed  这一周一天交易都没有：全店停业（圣诞节那周）
-- is_partial_week  不是首末周、也没停业，但营业天数 ≤ 正常天数 - 2
--                  为什么是"少 2 天以上"而不是"少 1 天"：
--                  少 1 天的周（5 天）基本都是英国的银行假日周一（复活节周一、五月的两个银行假日、
--                  八月银行假日、元旦补休），每年固定有 7–8 次，是正常经营节奏的一部分，
--                  批发客户的订单一般会挪到同一周的其他天，不当作不完整周。
--                  少 2 天以上的是圣诞前一周、复活节周（耶稣受难日 + 复活节周一）等，
--                  营业能力只剩三分之二或更少，销量明显偏低，需要标记（后续可剔除或按天数折算）。
-- is_warmup        客户分群的预热期（和 03_customers.sql 一致），构成指标在这段时间不可靠
CREATE OR REPLACE TABLE week_calendar AS
SELECT
    days.week_start,
    days.n_trading_days,
    days.n_trading_days = 0                                        AS is_store_closed,
    days.week_start IN ((SELECT MIN(week_start) FROM all_weeks),
                        (SELECT MAX(week_start) FROM all_weeks))   AS is_edge_week,
    (
        days.n_trading_days > 0
        AND days.n_trading_days <= normal.normal_days - 2
        AND days.week_start NOT IN ((SELECT MIN(week_start) FROM all_weeks),
                                    (SELECT MAX(week_start) FROM all_weeks))
    )                                                              AS is_partial_week,
    days.week_start < getvariable('warmup_end')                    AS is_warmup
FROM week_trading_days AS days
CROSS JOIN normal_trading_days AS normal
ORDER BY days.week_start;


-- ---------------------------------------------------------------------
-- 第 2 步：商品 × 周骨架 product_week_panel
-- 粒度：一行 = 一个商品在它"在售区间"内的一周
-- ---------------------------------------------------------------------

-- 2a：每个商品每周的销量（只算非首末周；同一周多行加总）
--   quantity_total      这一周的总销量（所有行）
--   quantity_low_price  其中 is_low_price 行的件数
--   quantity_huge_qty   其中 is_huge_qty 行的件数
--   quantity_bulk       其中 is_bulk_outlier 行（两条都满足，清仓式大单主定义）的件数
--   revenue_total       这一周的销售额 = SUM(quantity × price)
-- 分项列都是 quantity_total 的"一部分"，任何"不含"版本 = quantity_total - 对应分项，
-- 例如主口径的"不含清仓式大单" = quantity_total - quantity_bulk。
-- FILTER (WHERE ...) 是 DuckDB / PostgreSQL 语法，MySQL 写 SUM(CASE WHEN ... THEN quantity ELSE 0 END)
CREATE OR REPLACE TABLE product_week_sales AS
SELECT
    sales.stock_code,
    sales.week_start,
    CAST(SUM(sales.quantity) AS BIGINT)                                     AS quantity_total,
    CAST(COALESCE(SUM(sales.quantity) FILTER (WHERE sales.is_low_price), 0) AS BIGINT)
                                                                            AS quantity_low_price,
    CAST(COALESCE(SUM(sales.quantity) FILTER (WHERE sales.is_huge_qty), 0) AS BIGINT)
                                                                            AS quantity_huge_qty,
    CAST(COALESCE(SUM(sales.quantity) FILTER (WHERE sales.is_bulk_outlier), 0) AS BIGINT)
                                                                            AS quantity_bulk,
    round(SUM(sales.quantity * sales.price), 2)                             AS revenue_total
FROM sales
JOIN week_calendar AS calendar
    ON calendar.week_start = sales.week_start
WHERE NOT calendar.is_edge_week
GROUP BY sales.stock_code, sales.week_start;

-- 2b：每个商品的在售区间：第一次和最后一次有销量的周（首末周已经在 2a 里排除了）
-- 只在首末周卖过的商品没有区间，不进骨架（检查 4 会数有几个）
CREATE OR REPLACE TABLE product_life AS
SELECT
    stock_code,
    MIN(week_start) AS first_sale_week,
    MAX(week_start) AS last_sale_week
FROM product_week_sales
GROUP BY stock_code;

-- 2c：展开骨架：每个商品 × 在售区间内的每一周，再接上销量
--   区间内没销量的周：0（补零）
--   停业周：NULL（店没开，不是没人要；后面算均值、CV 时会自动跳过 NULL）
CREATE OR REPLACE TABLE product_week_panel AS
SELECT
    life.stock_code,
    calendar.week_start,
    CASE WHEN calendar.is_store_closed THEN NULL
         ELSE COALESCE(weekly.quantity_total, 0)     END   AS quantity_total,
    CASE WHEN calendar.is_store_closed THEN NULL
         ELSE COALESCE(weekly.quantity_low_price, 0) END   AS quantity_low_price,
    CASE WHEN calendar.is_store_closed THEN NULL
         ELSE COALESCE(weekly.quantity_huge_qty, 0)  END   AS quantity_huge_qty,
    CASE WHEN calendar.is_store_closed THEN NULL
         ELSE COALESCE(weekly.quantity_bulk, 0)      END   AS quantity_bulk,
    CASE WHEN calendar.is_store_closed THEN NULL
         ELSE COALESCE(weekly.revenue_total, 0)      END   AS revenue_total,
    calendar.is_store_closed,
    calendar.is_partial_week,
    calendar.is_warmup
FROM product_life AS life
JOIN week_calendar AS calendar
    ON  calendar.week_start BETWEEN life.first_sale_week AND life.last_sale_week
    AND NOT calendar.is_edge_week
LEFT JOIN product_week_sales AS weekly
    ON  weekly.stock_code = life.stock_code
    AND weekly.week_start = calendar.week_start;


-- ---------------------------------------------------------------------
-- 第 3 步：样本筛选 sample_selection
-- 粒度：一行 = 一档纳入门槛（主样本 / 稳健性样本）
-- ---------------------------------------------------------------------

-- 只看预热期之后（非首末周、非停业周）：2010-05-31 至 2011-11-28，共 78 个可用周。
-- 每个商品在这段时间里有销量的周数，达到门槛才纳入。
-- 门槛太低，CV、ADI 只靠几个点算，很不稳定；门槛太高，会把很多商品排除掉。
-- 注意：这个门槛用到了整个预热期之后的销量（包括之后用来测试的时间段），
-- 属于"选样本"层面的前视：它决定研究哪些商品，不进入任何模型特征。论文里要说明这一点。
CREATE OR REPLACE TABLE product_post_warmup AS
SELECT
    products.stock_code,
    COALESCE(COUNT(*) FILTER (WHERE panel.quantity_total > 0
                              AND NOT panel.is_warmup), 0)               AS n_weeks_with_sales,
    COALESCE(SUM(panel.quantity_total) FILTER (WHERE NOT panel.is_warmup), 0) AS quantity_post_warmup,
    COALESCE(SUM(panel.revenue_total)  FILTER (WHERE NOT panel.is_warmup), 0) AS revenue_post_warmup
FROM (SELECT DISTINCT stock_code FROM sales) AS products
LEFT JOIN product_week_panel AS panel
    ON panel.stock_code = products.stock_code
GROUP BY products.stock_code;

CREATE OR REPLACE TABLE sample_selection AS
SELECT
    tiers.sample_name,
    tiers.min_weeks_with_sales,
    (SELECT COUNT(*) FROM week_calendar
     WHERE NOT is_warmup AND NOT is_edge_week AND NOT is_store_closed)       AS n_post_warmup_weeks_available,
    COUNT(*)                                                                 AS n_products_total,
    COUNT(*) FILTER (WHERE products.n_weeks_with_sales >= tiers.min_weeks_with_sales)
                                                                             AS n_products_included,
    COUNT(*) FILTER (WHERE products.n_weeks_with_sales <  tiers.min_weeks_with_sales)
                                                                             AS n_products_excluded,
    COUNT(*) FILTER (WHERE products.n_weeks_with_sales = 0)                  AS n_excluded_no_post_warmup_sales,
    CAST(SUM(products.quantity_post_warmup) AS BIGINT)                       AS post_warmup_quantity_total,
    round(100.0 * SUM(products.quantity_post_warmup)
                  FILTER (WHERE products.n_weeks_with_sales < tiers.min_weeks_with_sales)
          / SUM(products.quantity_post_warmup), 2)                           AS pct_post_warmup_quantity_excluded,
    round(SUM(products.revenue_post_warmup), 2)                              AS post_warmup_revenue_total,
    round(100.0 * SUM(products.revenue_post_warmup)
                  FILTER (WHERE products.n_weeks_with_sales < tiers.min_weeks_with_sales)
          / SUM(products.revenue_post_warmup), 2)                            AS pct_post_warmup_revenue_excluded
FROM product_post_warmup AS products
CROSS JOIN (
    VALUES
        ('main',   getvariable('min_weeks_main')),
        ('robust', getvariable('min_weeks_robust'))
) AS tiers(sample_name, min_weeks_with_sales)
GROUP BY tiers.sample_name, tiers.min_weeks_with_sales
ORDER BY tiers.min_weeks_with_sales;


-- ---------------------------------------------------------------------
-- 保存结果
-- ---------------------------------------------------------------------

COPY (
    SELECT *
    FROM week_calendar
    ORDER BY week_start
) TO 'data/processed/week_calendar.parquet' (FORMAT parquet);

COPY (
    SELECT *
    FROM product_week_panel
    ORDER BY stock_code, week_start
) TO 'data/processed/product_week_panel.parquet' (FORMAT parquet);

-- ARRAY true：输出成一个 JSON 数组 [ {...}, {...} ]，前端可以直接读取
COPY sample_selection TO 'outputs/sample_selection.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 查看结果
-- ---------------------------------------------------------------------

-- 1. 周历概况：一共多少周，各种标记各有几周，正常每周营业几天
SELECT
    COUNT(*)                                       AS n_weeks,
    MIN(week_start)                                AS first_week,
    MAX(week_start)                                AS last_week,
    (SELECT normal_days FROM normal_trading_days)  AS normal_trading_days,
    COUNT(*) FILTER (WHERE is_edge_week)           AS n_edge_weeks,
    COUNT(*) FILTER (WHERE is_store_closed)        AS n_closed_weeks,
    COUNT(*) FILTER (WHERE is_partial_week)        AS n_partial_weeks,
    COUNT(*) FILTER (WHERE is_warmup)              AS n_warmup_weeks,
    COUNT(*) FILTER (WHERE NOT is_warmup AND NOT is_edge_week AND NOT is_store_closed)
                                                   AS n_post_warmup_usable_weeks
FROM week_calendar;

-- 2. 营业天数分布：每周营业几天，有几周
SELECT
    n_trading_days,
    COUNT(*) AS n_weeks
FROM week_calendar
GROUP BY n_trading_days
ORDER BY n_trading_days;

-- 3. 所有不正常的周（首末周、停业周、不完整周，以及只少 1 天、没标记为不完整的周）
SELECT
    week_start,
    n_trading_days,
    is_edge_week,
    is_store_closed,
    is_partial_week,
    is_warmup
FROM week_calendar
WHERE n_trading_days < (SELECT normal_days FROM normal_trading_days)
   OR is_edge_week
ORDER BY week_start;

-- 4. 骨架规模：商品数、行数、补零行、停业 NULL 行，以及没进骨架的商品（只在首末周卖过）
SELECT
    (SELECT COUNT(DISTINCT stock_code) FROM sales)                        AS n_products_clean,
    COUNT(DISTINCT stock_code)                                            AS n_products_in_panel,
    (SELECT COUNT(DISTINCT stock_code) FROM sales)
        - COUNT(DISTINCT stock_code)                                      AS n_products_only_in_edge_weeks,
    COUNT(*)                                                              AS n_rows,
    COUNT(*) FILTER (WHERE quantity_total > 0)                            AS n_rows_with_sales,
    COUNT(*) FILTER (WHERE quantity_total = 0)                            AS n_rows_zero_filled,
    COUNT(*) FILTER (WHERE quantity_total IS NULL)                        AS n_rows_closed_null,
    round(100.0 * COUNT(*) FILTER (WHERE quantity_total = 0)
          / COUNT(quantity_total), 2)                                     AS pct_zero_weeks
FROM product_week_panel;

-- 5. 样本筛选报告
SELECT *
FROM sample_selection;


-- ---------------------------------------------------------------------
-- 检查
-- ---------------------------------------------------------------------

-- 检查 1：骨架的总销量（非 NULL）= 清洗后数据在非首末周的总销量，四个销量列逐一对账
WITH clean_non_edge AS (
    SELECT *
    FROM sales
    WHERE week_start NOT IN (SELECT week_start FROM week_calendar WHERE is_edge_week)
)
SELECT
    (SELECT SUM(quantity_total)     FROM product_week_panel)                       AS panel_total,
    (SELECT SUM(quantity)           FROM clean_non_edge)                           AS clean_total,
    (SELECT SUM(quantity_low_price) FROM product_week_panel)                       AS panel_low_price,
    (SELECT SUM(quantity)           FROM clean_non_edge WHERE is_low_price)        AS clean_low_price,
    (SELECT SUM(quantity_huge_qty)  FROM product_week_panel)                       AS panel_huge_qty,
    (SELECT SUM(quantity)           FROM clean_non_edge WHERE is_huge_qty)         AS clean_huge_qty,
    (SELECT SUM(quantity_bulk)      FROM product_week_panel)                       AS panel_bulk,
    (SELECT SUM(quantity)           FROM clean_non_edge WHERE is_bulk_outlier)     AS clean_bulk,
    -- 分项不能超过总量，且清仓式大单（AND）不能超过任何一个分项（应为 0）
    (SELECT COUNT(*) FROM product_week_panel
     WHERE quantity_bulk > least(quantity_low_price, quantity_huge_qty)
        OR greatest(quantity_low_price, quantity_huge_qty) > quantity_total)      AS n_rows_inconsistent;
-- least() / greatest() 取几个值里的最小 / 最大值，MySQL 写法相同

-- 检查 2：每个商品在区间内没有缺周——行数应等于"首周到末周之间的周数"（区间内不会有首末周）
-- date_diff('week', a, b) 算两个日期相差几周；MySQL 写 TIMESTAMPDIFF(WEEK, a, b)
SELECT
    COUNT(*)                                                    AS n_products,
    COUNT(*) FILTER (WHERE n_rows <> expected_rows)             AS n_products_with_gaps,
    COUNT(*) FILTER (WHERE n_duplicate_weeks > 0)               AS n_products_with_duplicate_weeks
FROM (
    SELECT
        panel.stock_code,
        COUNT(*)                                                       AS n_rows,
        COUNT(*) - COUNT(DISTINCT panel.week_start)                    AS n_duplicate_weeks,
        date_diff('week', life.first_sale_week, life.last_sale_week) + 1 AS expected_rows
    FROM product_week_panel AS panel
    JOIN product_life AS life
        ON life.stock_code = panel.stock_code
    GROUP BY panel.stock_code, life.first_sale_week, life.last_sale_week
);

-- 检查 3：停业周全是 NULL，NULL 只出现在停业周；首末周不出现在骨架里
SELECT
    COUNT(*) FILTER (WHERE is_store_closed AND quantity_total IS NOT NULL)      AS n_closed_not_null,
    COUNT(*) FILTER (WHERE NOT is_store_closed AND quantity_total IS NULL)      AS n_null_not_closed,
    COUNT(*) FILTER (WHERE is_store_closed)                                     AS n_closed_rows,
    COUNT(*) FILTER (WHERE week_start IN (SELECT week_start FROM week_calendar
                                          WHERE is_edge_week))                  AS n_edge_week_rows
FROM product_week_panel;

-- 检查 4：每个商品的首末销售周确实有销量（区间两端不是补出来的 0）
SELECT
    COUNT(*) FILTER (WHERE panel.quantity_total IS NULL OR panel.quantity_total = 0) AS n_endpoints_without_sales
FROM product_life AS life
JOIN product_week_panel AS panel
    ON  panel.stock_code = life.stock_code
    AND panel.week_start IN (life.first_sale_week, life.last_sale_week);
