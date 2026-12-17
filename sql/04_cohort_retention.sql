-- =====================================================================
-- 04_cohort_retention.sql
-- 同期群留存分析：按客户第一次购买的月份分组（同期群 / cohort），
-- 看每组客户在之后第 1、2、3……个月还有多少比例回来购买。
--
-- 输入：data/processed/clean_transactions.parquet（02_clean.sql 生成）
-- 输出：outputs/cohort_retention.json  长表格式：每个同期群 × 第几个月 一行，给网站画热力图
--
-- 运行：python analysis/run_sql.py sql/04_cohort_retention.sql
--
-- 两个边界问题（结果解读时要注意）：
--   1. 2009-12 同期群是"左截断"的：数据从 2009-12-01 开始，在这之前就是老客户的人，
--      第一次出现在数据里也会被算进 2009-12 这一组，所以这一组的留存会明显偏高。
--   2. 2011-12 只有 1–9 日的数据，这个月的活跃人数偏低，不能当成留存下降。
-- =====================================================================

CREATE OR REPLACE VIEW sales AS
SELECT *
FROM read_parquet('data/processed/clean_transactions.parquet');


-- 第 1 步：每个客户在哪些月份有购买（一个月买多少次都只算一次"活跃"）
CREATE OR REPLACE TABLE customer_months AS
SELECT DISTINCT
    customer_id,
    CAST(date_trunc('month', invoice_date) AS DATE) AS activity_month
FROM sales
WHERE customer_id IS NOT NULL;


-- 第 2 步：每个客户的同期群 = 第一次购买的月份
CREATE OR REPLACE TABLE customer_cohorts AS
SELECT
    customer_id,
    MIN(activity_month) AS cohort_month
FROM customer_months
GROUP BY customer_id;


-- 第 3 步：每个同期群在第 k 个月有多少人活跃
-- date_diff('month', a, b)：a 到 b 相差几个月（DuckDB 函数）。
-- MySQL 对应 TIMESTAMPDIFF(MONTH, a, b)。
-- months_since_first = 0 就是首购当月，按定义留存率是 100%。
CREATE OR REPLACE TABLE cohort_activity AS
SELECT
    cohorts.cohort_month,
    date_diff('month', cohorts.cohort_month, months.activity_month) AS months_since_first,
    COUNT(DISTINCT months.customer_id)                              AS n_active_customers
FROM customer_months AS months
JOIN customer_cohorts AS cohorts
    ON cohorts.customer_id = months.customer_id
GROUP BY cohorts.cohort_month, months_since_first;


-- 第 4 步：留存率 = 第 k 个月活跃人数 / 同期群总人数
CREATE OR REPLACE TABLE cohort_retention AS
WITH cohort_sizes AS (
    SELECT
        cohort_month,
        COUNT(*) AS cohort_size
    FROM customer_cohorts
    GROUP BY cohort_month
)
SELECT
    activity.cohort_month,
    sizes.cohort_size,
    activity.months_since_first,
    activity.n_active_customers,
    round(100.0 * activity.n_active_customers / sizes.cohort_size, 2)  AS retention_pct,
    activity.cohort_month = DATE '2009-12-01'                          AS is_left_censored_cohort,
    activity.cohort_month + to_months(activity.months_since_first::INTEGER) = DATE '2011-12-01'
                                                                       AS is_partial_month
FROM cohort_activity AS activity
JOIN cohort_sizes AS sizes
    ON sizes.cohort_month = activity.cohort_month
ORDER BY activity.cohort_month, activity.months_since_first;


-- 保存结果
COPY cohort_retention TO 'outputs/cohort_retention.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 查看结果
-- ---------------------------------------------------------------------

-- 1. 留存矩阵（节选第 1、2、3、6、12 个月）
-- PIVOT 是 DuckDB 的语法：把长表"转"成宽表，每个 months_since_first 变成一列。
-- MySQL 没有 PIVOT，要写成 MAX(CASE WHEN months_since_first = 1 THEN retention_pct END) AS m1 ...
PIVOT (
    SELECT cohort_month, cohort_size, months_since_first, retention_pct
    FROM cohort_retention
)
ON months_since_first IN (1, 2, 3, 6, 12)
USING first(retention_pct)
ORDER BY cohort_month;

-- 2. 平均留存曲线：不含 2009-12 同期群和 2011-12 的不完整月份，
-- 按同期群人数加权（大的同期群权重大），只算至少有 3 个同期群的月份
SELECT
    months_since_first,
    COUNT(*)                                                      AS n_cohorts,
    SUM(cohort_size)                                              AS n_customers,
    round(100.0 * SUM(n_active_customers) / SUM(cohort_size), 2)  AS weighted_retention_pct
FROM cohort_retention
WHERE NOT is_left_censored_cohort
  AND NOT is_partial_month
  AND months_since_first BETWEEN 1 AND 12
GROUP BY months_since_first
HAVING COUNT(*) >= 3
ORDER BY months_since_first;

-- 3. 左截断的影响：2009-12 同期群 vs 其他同期群的第 1 个月留存
-- 和查询 2 一样排除 2011-12 的不完整月份（2011-11 同期群的第 1 个月），两边口径一致
SELECT
    is_left_censored_cohort,
    SUM(cohort_size)                                              AS n_customers,
    round(100.0 * SUM(n_active_customers) / SUM(cohort_size), 2)  AS month1_retention_pct
FROM cohort_retention
WHERE months_since_first = 1
  AND NOT is_partial_month
GROUP BY is_left_censored_cohort;

-- 4. 同期群大小（每月新增客户数），看季节性
SELECT
    cohort_month,
    cohort_size
FROM cohort_retention
WHERE months_since_first = 0
ORDER BY cohort_month;
