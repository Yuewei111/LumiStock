-- =====================================================================
-- 03_customers.sql
-- 按时间切片的客户分群：判断每个客户在【每一周】属于哪一类。
--
--   new             新客：在这一周之前从未购买过（这一周是第一次买）
--   high_frequency  高频：在这一周之前的 26 周内，下单 ≥ 6 次（平均每月至少一次）
--   repeat          复购：以前买过，但不够高频
--
-- 高频阈值 6 是只用预热期（前 26 周）的数据选的，见下面"阈值选择"一节；
-- 另用 3 次和 13 次两个阈值做稳健性检验（检查 5）。
--
-- 防止信息泄露（CLAUDE.md 第 5 节）：
-- 判断第 w 周的分群时，只用第 w 周【之前】的历史，不包括第 w 周本身，更不包括未来。
-- 同一个客户在不同周可以属于不同的类别（例如第一次买是 new，之后变成 repeat，再变成 high_frequency）。
--
-- 输入：data/processed/clean_transactions.parquet（02_clean.sql 生成）
-- 输出：data/processed/customer_week_segments.parquet  每个客户、每个有购买的周的分群
--       outputs/segment_weekly_summary.json             每周各类客户的人数和销量，给网站画图
--
-- 运行：python analysis/run_sql.py sql/03_customers.sql
-- =====================================================================

-- 高频阈值：过去 26 周内下单次数 ≥ 这个数就算高频（选择理由见"阈值选择"一节）
-- SET VARIABLE 是 DuckDB 的变量写法，读取用 getvariable('名字')；MySQL 对应 SET @high_frequency_threshold = 6;
SET VARIABLE high_frequency_threshold = 6;

-- 预热期结束日：数据第一周的周一 2009-11-30 加 26 周（182 天）= 2010-05-31（周一）。
-- 这一天之前的周，没有人有完整的 26 周历史，分群结果不可靠。
SET VARIABLE warmup_end = DATE '2010-05-31';

CREATE OR REPLACE VIEW sales AS
SELECT *
FROM read_parquet('data/processed/clean_transactions.parquet');


-- ---------------------------------------------------------------------
-- 第 1 步：客户 × 周 的购买汇总
-- ---------------------------------------------------------------------

-- date_trunc('week', ...) 把时间截到所在周的周一（ISO 周）。
-- MySQL 没有 date_trunc，要写成 DATE_SUB(date, INTERVAL WEEKDAY(date) DAY)。
CREATE OR REPLACE TABLE customer_weeks AS
SELECT
    customer_id,
    CAST(date_trunc('week', invoice_date) AS DATE)  AS week_start,
    COUNT(DISTINCT invoice)                         AS n_invoices,
    CAST(SUM(quantity) AS BIGINT)                   AS quantity
FROM sales
WHERE customer_id IS NOT NULL
GROUP BY customer_id, week_start;


-- ---------------------------------------------------------------------
-- 第 2 步：每个客户在每一周之前的购买历史
-- ---------------------------------------------------------------------

-- 两个窗口函数，都是"只往回看、不含本周"：
--   prior_invoices_all：从有数据以来到上一周，累计下单次数
--     ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING = 从第一行到上一行（按行数数）
--   prior_invoices_26w：过去 26 周（不含本周）的下单次数
--     RANGE BETWEEN INTERVAL 182 DAY PRECEDING AND INTERVAL 7 DAY PRECEDING
--     = week_start 落在 [本周 - 182 天, 本周 - 7 天] 之间的行（按日期值算，不是按行数）
--     week_start 都是周一，所以这个区间正好是"本周之前的第 1 周到第 26 周"这 26 个完整的周，不含本周。
--     例：本周是 2010-05-31，包含 2009-11-30（= 本周 - 182 天）到 2010-05-24（= 本周 - 7 天）。
--     用 RANGE 而不是 ROWS，是因为客户不是每周都买，第 26 行之前不等于 26 周之前。
-- MySQL 8 也支持这两种窗口写法。
-- SUM 的结果在 DuckDB 里是 HUGEINT（128 位整数），存 parquet 时会变成 DOUBLE，所以转回 BIGINT。
CREATE OR REPLACE TABLE customer_week_history AS
SELECT
    customer_id,
    week_start,
    n_invoices,
    quantity,
    CAST(COALESCE(SUM(n_invoices) OVER (
        PARTITION BY customer_id
        ORDER BY week_start
        ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
    ), 0) AS BIGINT) AS prior_invoices_all,
    CAST(COALESCE(SUM(n_invoices) OVER (
        PARTITION BY customer_id
        ORDER BY week_start
        RANGE BETWEEN INTERVAL 182 DAY PRECEDING AND INTERVAL 7 DAY PRECEDING
    ), 0) AS BIGINT) AS prior_invoices_26w
FROM customer_weeks;


-- ---------------------------------------------------------------------
-- 阈值选择：只用预热期的数据决定"高频"的门槛
-- ---------------------------------------------------------------------

-- 为什么只能用预热期：如果看了 2011 年的数据再定阈值，等于用"未来"的信息设计规则（设计层面的前视）。
-- 预热期（week_start < 2010-05-31）正好 26 周，和高频的回看窗口一样长。
-- 下面数的是：预热期内有购买的每个客户，在这 26 周里一共下了几单。
-- 这等于"站在 2010-05-31 这一周往回看"时每个客户的 prior_invoices_26w，
-- 是第一次能看到完整 26 周历史的时点，用它来定阈值不用到之后的任何数据。
-- （预热期中途才第一次出现的客户，观察期不满 26 周，次数会偏少，这一点要在论文里说明。）
--
-- 选择规则：同时满足"业务上好解释"和"在分布上是少数头部客户"
--   主阈值 6 次：26 周约等于 6 个月，≥ 6 次 =【平均每月至少一单】；
--                 同时预热期活跃客户下单次数的 90% 分位数是 5 次，≥ 6 次正好是前 10% 的客户。
--   低阈值 3 次：平均每两个月一单（稳健性检验用）
--   高阈值 13 次：平均每两周一单（稳健性检验用）
-- 下面两个查询打印分布，数字以运行结果为准。

-- 阈值选择 1：预热期客户 26 周下单次数的分位数
WITH warmup_customers AS (
    SELECT
        customer_id,
        SUM(n_invoices) AS n_invoices_26w
    FROM customer_weeks
    WHERE week_start < getvariable('warmup_end')
    GROUP BY customer_id
)
SELECT
    COUNT(*)                                    AS n_customers_in_warmup,
    -- quantile_disc 取分布里真实存在的值（离散分位数）；MySQL 没有内置分位数函数
    quantile_disc(n_invoices_26w, 0.50)         AS p50,
    quantile_disc(n_invoices_26w, 0.75)         AS p75,
    quantile_disc(n_invoices_26w, 0.80)         AS p80,
    quantile_disc(n_invoices_26w, 0.90)         AS p90,
    quantile_disc(n_invoices_26w, 0.95)         AS p95,
    quantile_disc(n_invoices_26w, 0.99)         AS p99
FROM warmup_customers;

-- 阈值选择 2：三个候选阈值各覆盖多少客户、多少销量（只用预热期数据）
WITH warmup_customers AS (
    SELECT
        customer_id,
        SUM(n_invoices) AS n_invoices_26w,
        SUM(quantity)   AS quantity_26w
    FROM customer_weeks
    WHERE week_start < getvariable('warmup_end')
    GROUP BY customer_id
)
SELECT
    candidate.threshold,
    candidate.meaning,
    COUNT(*) FILTER (WHERE customers.n_invoices_26w >= candidate.threshold)       AS n_customers_at_or_above,
    round(100.0 * COUNT(*) FILTER (WHERE customers.n_invoices_26w >= candidate.threshold)
          / COUNT(*), 1)                                                         AS pct_customers,
    round(100.0 * SUM(customers.quantity_26w) FILTER (WHERE customers.n_invoices_26w >= candidate.threshold)
          / SUM(customers.quantity_26w), 1)                                      AS pct_quantity
FROM warmup_customers AS customers
CROSS JOIN (
    VALUES
        (3,  'about one order every two months (low, robustness)'),
        (6,  'about one order per month (main)'),
        (13, 'about one order every two weeks (high, robustness)')
) AS candidate(threshold, meaning)
GROUP BY candidate.threshold, candidate.meaning
ORDER BY candidate.threshold;


-- ---------------------------------------------------------------------
-- 第 3 步：分群
-- ---------------------------------------------------------------------

-- is_warmup：数据从 2009-12-01 开始，前 26 周里没有人有完整的 26 周历史，
-- "高频"会被低估、"新客"会被高估（老客户第一次出现在数据里也会被当成新客）。
-- 这段时间标记为预热期，后续分析默认从预热期之后开始。
-- 注意：预热期的交易照常计入客户历史（第 2 步的累计和 26 周计数都包含它们），
-- 只是预热期这些周本身的分群结果不拿来分析。首周 2009-11-30 只有 12/1–12/6 的数据，
-- 它同样计入客户历史；它不进周度需求序列，是 06_week_calendar.sql 的事。
CREATE OR REPLACE TABLE customer_week_segments AS
SELECT
    customer_id,
    week_start,
    n_invoices,
    quantity,
    prior_invoices_all,
    prior_invoices_26w,
    CASE
        WHEN prior_invoices_all = 0                                        THEN 'new'
        WHEN prior_invoices_26w >= getvariable('high_frequency_threshold') THEN 'high_frequency'
        ELSE 'repeat'
    END                                          AS segment,
    week_start < getvariable('warmup_end')       AS is_warmup
FROM customer_week_history;


-- ---------------------------------------------------------------------
-- 保存结果
-- ---------------------------------------------------------------------

COPY (
    SELECT *
    FROM customer_week_segments
    ORDER BY customer_id, week_start
) TO 'data/processed/customer_week_segments.parquet' (FORMAT parquet);

-- 每周各类客户的人数和销量。没有客户 ID 的销量单独作为 'unknown' 一类，
-- 这样四类加起来正好是全店每周总销量。
COPY (
    WITH segment_rows AS (
        SELECT
            week_start,
            segment,
            COUNT(*)       AS n_customers,
            SUM(quantity)  AS quantity
        FROM customer_week_segments
        GROUP BY week_start, segment

        UNION ALL

        SELECT
            CAST(date_trunc('week', invoice_date) AS DATE) AS week_start,
            'unknown'                                      AS segment,
            NULL                                           AS n_customers,
            SUM(quantity)                                  AS quantity
        FROM sales
        WHERE customer_id IS NULL
        GROUP BY 1
    )
    SELECT
        week_start,
        segment,
        n_customers,
        quantity,
        week_start < getvariable('warmup_end') AS is_warmup
    FROM segment_rows
    ORDER BY week_start, segment
) TO 'outputs/segment_weekly_summary.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 检查
-- ---------------------------------------------------------------------

-- 检查 1：防泄露——每个客户只有一周是 new，而且是他最早的那一周
SELECT
    COUNT(DISTINCT customer_id)                                   AS n_customers,
    COUNT(*) FILTER (WHERE segment = 'new')                       AS n_new_customer_weeks,
    COUNT(*) FILTER (WHERE segment = 'new'
                     AND week_start <> first_week)                AS n_new_not_in_first_week
FROM (
    SELECT
        *,
        MIN(week_start) OVER (PARTITION BY customer_id) AS first_week
    FROM customer_week_segments
);

-- 检查 2：抽一个客户看时间线，确认历史计数不含本周（prior 列应该是"到上一周为止"）
SELECT
    week_start,
    n_invoices,
    prior_invoices_all,
    prior_invoices_26w,
    segment
FROM customer_week_segments
WHERE customer_id = (
    SELECT customer_id
    FROM customer_week_segments
    GROUP BY customer_id
    HAVING COUNT(*) BETWEEN 25 AND 30
    ORDER BY customer_id
    LIMIT 1
)
ORDER BY week_start
LIMIT 20;

-- 检查 3：预热期之后，各类客户的"客户周"数量和销量占比（含没有客户 ID 的部分）
WITH segment_quantity AS (
    SELECT segment, COUNT(*) AS n_customer_weeks, SUM(quantity) AS quantity
    FROM customer_week_segments
    WHERE NOT is_warmup
    GROUP BY segment

    UNION ALL

    SELECT 'unknown', NULL, SUM(quantity)
    FROM sales
    WHERE customer_id IS NULL
      AND invoice_date >= getvariable('warmup_end')
)
SELECT
    segment,
    n_customer_weeks,
    quantity,
    round(100.0 * quantity / SUM(quantity) OVER (), 2) AS pct_quantity
FROM segment_quantity
ORDER BY quantity DESC;

-- 检查 4：预热期前后对比——预热期内新客占比应该明显偏高
SELECT
    is_warmup,
    round(100.0 * SUM(quantity) FILTER (WHERE segment = 'new')            / SUM(quantity), 2) AS pct_qty_new,
    round(100.0 * SUM(quantity) FILTER (WHERE segment = 'repeat')         / SUM(quantity), 2) AS pct_qty_repeat,
    round(100.0 * SUM(quantity) FILTER (WHERE segment = 'high_frequency') / SUM(quantity), 2) AS pct_qty_high_frequency
FROM customer_week_segments
GROUP BY is_warmup
ORDER BY is_warmup;

-- 检查 5：阈值稳健性——高频阈值换成 3 / 6 / 13 次时，各类客户的销量占比（预热期之后，只算有 ID 的销量）
-- 6 是主阈值，3 和 13 是"阈值选择"一节定下的低 / 高替代阈值
SELECT
    threshold,
    round(100.0 * SUM(quantity) FILTER (WHERE prior_invoices_all = 0) / SUM(quantity), 2)
        AS pct_qty_new,
    round(100.0 * SUM(quantity) FILTER (WHERE prior_invoices_26w < threshold
                                        AND prior_invoices_all > 0) / SUM(quantity), 2)
        AS pct_qty_repeat,
    round(100.0 * SUM(quantity) FILTER (WHERE prior_invoices_26w >= threshold
                                        AND prior_invoices_all > 0) / SUM(quantity), 2)
        AS pct_qty_high_frequency,
    COUNT(DISTINCT customer_id) FILTER (WHERE prior_invoices_26w >= threshold
                                        AND prior_invoices_all > 0)
        AS n_customers_ever_high_frequency
FROM customer_week_segments,
     (VALUES (3), (6), (13)) AS thresholds(threshold)
WHERE NOT is_warmup
GROUP BY threshold
ORDER BY threshold;
