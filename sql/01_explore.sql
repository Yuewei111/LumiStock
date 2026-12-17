-- =====================================================================
-- 01_explore.sql
-- 原始数据的初步探索。只看、不删，目的是用数据核实 CLAUDE.md 第 5 节的
-- 清洗规则，为 02_clean.sql 提供依据。
--
-- 运行：python analysis/run_sql.py sql/01_explore.sql
-- 前置：先运行 sql/00_load_raw.sql 生成 parquet；第 11 节读清洗后的数据，还要先运行 sql/02_clean.sql
-- =====================================================================

-- DuckDB 可以直接把 parquet 文件当表查询，不需要先导入（MySQL 做不到）
CREATE OR REPLACE VIEW raw AS
SELECT *
FROM read_parquet('data/processed/raw_transactions.parquet');


-- ---------------------------------------------------------------------
-- 1. 总体规模
-- ---------------------------------------------------------------------

-- 1. 总体规模：行数、时间范围、发票 / 商品 / 客户 / 国家数
SELECT
    COUNT(*)                     AS n_rows,
    MIN(invoice_date)            AS first_date,
    MAX(invoice_date)            AS last_date,
    COUNT(DISTINCT invoice)      AS n_invoices,
    COUNT(DISTINCT stock_code)   AS n_stock_codes,
    COUNT(DISTINCT customer_id)  AS n_customers,
    COUNT(DISTINCT country)      AS n_countries
FROM raw;


-- ---------------------------------------------------------------------
-- 2. 缺失值
-- ---------------------------------------------------------------------

-- 2. 每列缺失行数及占比
-- COUNT(*) FILTER (WHERE ...) 是 DuckDB / PostgreSQL 语法，
-- MySQL 里要写成 SUM(CASE WHEN ... THEN 1 ELSE 0 END)
SELECT
    COUNT(*) FILTER (WHERE invoice IS NULL)       AS invoice_null,
    COUNT(*) FILTER (WHERE stock_code IS NULL)    AS stock_code_null,
    COUNT(*) FILTER (WHERE description IS NULL)   AS description_null,
    COUNT(*) FILTER (WHERE quantity IS NULL)      AS quantity_null,
    COUNT(*) FILTER (WHERE invoice_date IS NULL)  AS invoice_date_null,
    COUNT(*) FILTER (WHERE price IS NULL)         AS price_null,
    COUNT(*) FILTER (WHERE customer_id IS NULL)   AS customer_id_null,
    round(100.0 * COUNT(*) FILTER (WHERE customer_id IS NULL) / COUNT(*), 2)
                                                  AS customer_id_null_pct,
    COUNT(*) FILTER (WHERE country IS NULL)       AS country_null
FROM raw;


-- ---------------------------------------------------------------------
-- 3. 取消单与退货
-- ---------------------------------------------------------------------

-- 3a. 发票号的首字符类型：纯数字是正常订单，C 是取消单，其他字母要查是什么
SELECT
    CASE
        WHEN regexp_matches(invoice, '^[0-9]+$') THEN 'digits only'
        ELSE 'starts with ' || left(invoice, 1)
    END                         AS invoice_type,
    COUNT(*)                    AS n_rows,
    COUNT(DISTINCT invoice)     AS n_invoices
FROM raw
GROUP BY invoice_type
ORDER BY n_rows DESC;

-- 3b. 发票类型 × 数量正负 交叉表：取消单是否都是负数量？正常单里有没有负数量？
SELECT
    CASE WHEN invoice LIKE 'C%' THEN 'C (cancel)' ELSE 'not C' END  AS invoice_type,
    CASE
        WHEN quantity > 0 THEN 'quantity > 0'
        WHEN quantity = 0 THEN 'quantity = 0'
        ELSE 'quantity < 0'
    END                                                              AS quantity_sign,
    COUNT(*)                                                         AS n_rows
FROM raw
GROUP BY ALL          -- GROUP BY ALL：DuckDB 特有，自动按所有非聚合列分组
ORDER BY invoice_type, quantity_sign;

-- 3c. 非 C 开头、数量 ≤ 0 的行长什么样（看描述判断是什么情况）
SELECT
    description,
    COUNT(*)                     AS n_rows,
    SUM(quantity)                AS total_quantity,
    COUNT(*) FILTER (WHERE customer_id IS NULL) AS n_no_customer,
    MIN(price)                   AS min_price,
    MAX(price)                   AS max_price
FROM raw
WHERE invoice NOT LIKE 'C%'
  AND quantity <= 0
GROUP BY description
ORDER BY n_rows DESC
LIMIT 15;

-- 3d. 非 C、非纯数字的发票（如 A 开头）明细
SELECT *
FROM raw
WHERE NOT regexp_matches(invoice, '^[0-9]+$')
  AND invoice NOT LIKE 'C%'
LIMIT 10;


-- ---------------------------------------------------------------------
-- 4. 价格
-- ---------------------------------------------------------------------

-- 4. 价格分布：负价、零价、正价各多少行
SELECT
    CASE
        WHEN price < 0 THEN 'price < 0'
        WHEN price = 0 THEN 'price = 0'
        ELSE 'price > 0'
    END                                          AS price_sign,
    COUNT(*)                                     AS n_rows,
    COUNT(*) FILTER (WHERE customer_id IS NULL)  AS n_no_customer,
    COUNT(*) FILTER (WHERE quantity <= 0)        AS n_quantity_le_0
FROM raw
GROUP BY price_sign
ORDER BY price_sign;


-- ---------------------------------------------------------------------
-- 5. 完全重复的行
-- ---------------------------------------------------------------------

-- 5. 完全重复：所有业务字段都相同的行（不比较 source_sheet）
-- SELECT * EXCLUDE (...) 是 DuckDB 特有语法：选出除指定列外的所有列，MySQL 没有
WITH row_counts AS (
    SELECT
        * EXCLUDE (source_sheet),
        COUNT(*) AS copies
    FROM raw
    GROUP BY ALL
)
SELECT
    COUNT(*)                                      AS n_distinct_rows,
    SUM(copies)                                   AS n_total_rows,
    SUM(copies - 1)                               AS n_extra_duplicate_rows,
    COUNT(*) FILTER (WHERE copies > 1)            AS n_rows_having_duplicates,
    MAX(copies)                                   AS max_copies
FROM row_counts;

-- 5b. 同一 sheet 内部的重复（把 source_sheet 也作为比较字段，跨 sheet 的相同行就不算重复了）
WITH row_counts_per_sheet AS (
    SELECT
        *,
        COUNT(*) AS copies
    FROM raw
    GROUP BY ALL
)
SELECT
    source_sheet,
    SUM(copies - 1) AS n_extra_duplicate_rows_within_sheet
FROM row_counts_per_sheet
GROUP BY source_sheet
ORDER BY source_sheet;


-- ---------------------------------------------------------------------
-- 6. 两个 sheet 是否时间重叠
-- ---------------------------------------------------------------------

-- 6a. 每个 sheet 的时间范围
SELECT
    source_sheet,
    MIN(invoice_date) AS first_date,
    MAX(invoice_date) AS last_date,
    COUNT(*)          AS n_rows
FROM raw
GROUP BY source_sheet
ORDER BY source_sheet;

-- 6b. 重叠时段内，两个 sheet 是否包含相同的发票
WITH overlap_window AS (
    SELECT
        (SELECT MIN(invoice_date) FROM raw WHERE source_sheet = 'Year 2010-2011') AS overlap_start,
        (SELECT MAX(invoice_date) FROM raw WHERE source_sheet = 'Year 2009-2010') AS overlap_end
)
SELECT
    source_sheet,
    COUNT(*)                 AS n_rows_in_overlap,
    COUNT(DISTINCT invoice)  AS n_invoices_in_overlap
FROM raw, overlap_window
WHERE invoice_date BETWEEN overlap_start AND overlap_end
GROUP BY source_sheet
ORDER BY source_sheet;

-- 6c. 两个 sheet 都出现的发票数量
SELECT COUNT(*) AS n_invoices_in_both_sheets
FROM (
    SELECT invoice
    FROM raw
    GROUP BY invoice
    HAVING COUNT(DISTINCT source_sheet) = 2
);

-- 6d. 重叠时段内两个 sheet 的数据是否逐行完全相同
-- EXCEPT ALL：返回在左边出现、右边没有的行（考虑重复次数）。两个方向都是 0 说明完全相同。
-- MySQL 8.0.31 起才支持 EXCEPT，更早的版本要用 LEFT JOIN ... WHERE ... IS NULL 来模拟
WITH sheet_2009_overlap AS (
    SELECT * EXCLUDE (source_sheet)
    FROM raw
    WHERE source_sheet = 'Year 2009-2010'
      AND invoice_date >= TIMESTAMP '2010-12-01'
),
sheet_2010_overlap AS (
    SELECT * EXCLUDE (source_sheet)
    FROM raw
    WHERE source_sheet = 'Year 2010-2011'
      AND invoice_date < TIMESTAMP '2010-12-10'
)
SELECT
    (SELECT COUNT(*) FROM sheet_2009_overlap) AS n_rows_2009_sheet,
    (SELECT COUNT(*) FROM sheet_2010_overlap) AS n_rows_2010_sheet,
    (SELECT COUNT(*) FROM (SELECT * FROM sheet_2009_overlap
                           EXCEPT ALL
                           SELECT * FROM sheet_2010_overlap)) AS n_only_in_2009_sheet,
    (SELECT COUNT(*) FROM (SELECT * FROM sheet_2010_overlap
                           EXCEPT ALL
                           SELECT * FROM sheet_2009_overlap)) AS n_only_in_2010_sheet;


-- ---------------------------------------------------------------------
-- 7. 非商品编码
-- ---------------------------------------------------------------------

-- 7a. 编码格式分布：正常商品编码是 5 位数字，后面可能跟字母（如 79323P）
SELECT
    regexp_matches(stock_code, '^[0-9]{5}[A-Za-z]*$')  AS looks_like_product,
    COUNT(*)                                           AS n_rows,
    COUNT(DISTINCT stock_code)                         AS n_codes
FROM raw
GROUP BY looks_like_product;

-- 7b. 不符合商品格式的编码明细（按行数排序）
-- any_value() 随便取一个描述作为示例；MySQL 8 对应 ANY_VALUE()
SELECT
    stock_code,
    any_value(description)   AS example_description,
    COUNT(*)                 AS n_rows,
    SUM(quantity)            AS total_quantity,
    round(SUM(quantity * price), 2) AS total_value
FROM raw
WHERE NOT regexp_matches(stock_code, '^[0-9]{5}[A-Za-z]*$')
GROUP BY stock_code
ORDER BY n_rows DESC
LIMIT 60;


-- ---------------------------------------------------------------------
-- 8. 极端数量
-- ---------------------------------------------------------------------

-- 8a. 数量绝对值最大的 15 行
SELECT invoice, stock_code, description, quantity, invoice_date, price, customer_id
FROM raw
ORDER BY abs(quantity) DESC
LIMIT 15;

-- 8b. 数量 >= 10000 的订单，是否有之后同客户、同商品、同数量的取消单
SELECT
    original.invoice,
    original.stock_code,
    original.quantity,
    original.price,
    original.customer_id,
    COUNT(cancel.invoice) AS n_matching_cancels
FROM raw AS original
LEFT JOIN raw AS cancel
    ON  cancel.invoice LIKE 'C%'
    AND cancel.stock_code   = original.stock_code
    AND cancel.customer_id  = original.customer_id
    AND cancel.quantity     = -original.quantity
    AND cancel.invoice_date >= original.invoice_date
WHERE original.quantity >= 10000
GROUP BY ALL
ORDER BY original.quantity DESC;

-- 8c. 正常订单数量的分位数（只看 quantity > 0 的行）
-- quantile_cont 是 DuckDB 的连续分位数函数，MySQL 没有内置分位数函数
SELECT
    quantile_cont(quantity, 0.50)   AS p50,
    quantile_cont(quantity, 0.90)   AS p90,
    quantile_cont(quantity, 0.99)   AS p99,
    quantile_cont(quantity, 0.999)  AS p999,
    MAX(quantity)                   AS max_quantity
FROM raw
WHERE quantity > 0;


-- ---------------------------------------------------------------------
-- 9. 国家
-- ---------------------------------------------------------------------

-- 9. 国家分布（前 10）：行数、行数占比、客户数
SELECT
    country,
    COUNT(*)                                          AS n_rows,
    round(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_rows,
    COUNT(DISTINCT customer_id)                       AS n_customers
FROM raw
GROUP BY country
ORDER BY n_rows DESC
LIMIT 10;


-- ---------------------------------------------------------------------
-- 10. 取消单与原订单的时间间隔（24 小时规则的依据）
-- ---------------------------------------------------------------------

-- 说明：取消单离它对应的原订单隔了多久
-- 目的：02_clean.sql 第 4 步只删除"24 小时内被全额取消"的原订单，这张表说明间隔是怎么分布的。
--
-- 口径（只读原始数据，不依赖 02）：
--   范围：去掉 sheet 重叠部分（见第 6 节）之后的数据；取消单 = Invoice 以 C 开头且数量 < 0 的行，共 19,164 行
--   配对：同一客户、同一商品编码（原始写法，未统一大小写）、数量正好相反、原订单在取消单之前（或同一时刻）
--   一张取消单有多个候选原订单时，取时间上最近的那个；没有客户 ID 的取消单配不上
--   间隔用分钟算：< 60 分钟 / 60 分钟–24 小时 / 1–7 天 / 7–30 天 / 30 天以上（左闭右开）
--
-- 注意：learning/02_clean.md 里的表（6,553 行配上；1,078 / 367 / 1,361 / 1,805 / 1,942）
-- 是当时临时查询的结果，查询没有保存，用这里的口径只能复现分母 19,164，配上的行数是 6,606。
-- 试过几种可能的口径（先去重、严格早于、只在同一 sheet 内配对、价格也相同、取最早的原订单），
-- 都对不上原来的数字。以这里的查询为准。
-- 这里也不是一对一配对（两张取消单可能配到同一个原订单），只用来看间隔分布；
-- 真正删除时的一对一配对见 02_clean.sql 第 4 步。

-- 10. 取消间隔分布：每个间隔档的配对数和件数
WITH raw_no_overlap AS (
    SELECT
        *,
        row_number() OVER () AS row_id
    FROM raw
    WHERE NOT (source_sheet = 'Year 2009-2010'
               AND invoice_date >= TIMESTAMP '2010-12-01')
),
cancels AS (
    SELECT *
    FROM raw_no_overlap
    WHERE invoice LIKE 'C%'
      AND quantity < 0
),
nearest_original AS (
    SELECT
        cancel.row_id                                                  AS cancel_row_id,
        -cancel.quantity                                               AS cancelled_quantity,
        date_diff('minute', original.invoice_date, cancel.invoice_date) AS minutes_between
    FROM cancels AS cancel
    JOIN raw_no_overlap AS original
        ON  original.customer_id  = cancel.customer_id
        AND original.stock_code   = cancel.stock_code
        AND original.quantity     = -cancel.quantity
        AND original.invoice NOT LIKE 'C%'
        AND original.invoice_date <= cancel.invoice_date
    -- QUALIFY：DuckDB 特有，对窗口函数结果过滤；MySQL 要套一层子查询再 WHERE rn = 1
    QUALIFY row_number() OVER (
        PARTITION BY cancel.row_id
        ORDER BY original.invoice_date DESC, original.row_id DESC
    ) = 1
),
bucketed AS (
    SELECT
        CASE
            WHEN minutes_between < 60             THEN '1. < 1 hour'
            WHEN minutes_between < 24 * 60        THEN '2. 1-24 hours'
            WHEN minutes_between < 7 * 24 * 60    THEN '3. 1-7 days'
            WHEN minutes_between < 30 * 24 * 60   THEN '4. 7-30 days'
            ELSE                                       '5. > 30 days'
        END                 AS gap_bucket,
        cancelled_quantity
    FROM nearest_original
)
SELECT
    gap_bucket,
    COUNT(*)                                            AS n_pairs,
    SUM(cancelled_quantity)                             AS total_quantity,
    round(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)  AS pct_of_matched,
    (SELECT COUNT(*) FROM cancels)                      AS n_cancel_rows_total
FROM bucketed
GROUP BY gap_bucket
ORDER BY gap_bucket;


-- ---------------------------------------------------------------------
-- 11. 客户一年下几单（高频阈值讨论的背景）
-- ---------------------------------------------------------------------

-- 说明：客户年下单次数分布（窗口 2010-12-10 至 2011-12-09）
-- 目的：复现 learning/03_customers.md 里"4,260 个客户一年下几单"的表。
-- 注意两点：
--   1. 窗口【不是】2011 自然年，而是数据最后一天往前推一整年：2010-12-10 至 2011-12-09。
--      按 2011 自然年算是 4,213 人，数字会不一样。
--   2. 这一段读的是清洗后的数据 clean_transactions.parquet，要先运行 02_clean.sql。
--      下单次数 = 不同发票数；销量占比只算有客户 ID 的销量。
-- 这张表用到了预热期之后的数据，只作为描述统计；03_customers.sql 的高频阈值改为只用预热期数据选定。

-- 11. 客户年下单次数分布：每档的客户数和销量占比（应复现 4,260 / 1,516 / 1,693 / 692 / 263 / 96）
WITH customer_year AS (
    SELECT
        customer_id,
        COUNT(DISTINCT invoice)  AS n_invoices,
        SUM(quantity)            AS quantity
    FROM read_parquet('data/processed/clean_transactions.parquet')
    WHERE customer_id IS NOT NULL
      AND invoice_date >= TIMESTAMP '2010-12-10'
      AND invoice_date <  TIMESTAMP '2011-12-10'
    GROUP BY customer_id
)
SELECT
    CASE
        WHEN n_invoices = 1   THEN '1'
        WHEN n_invoices <= 4  THEN '2-4'
        WHEN n_invoices <= 9  THEN '5-9'
        WHEN n_invoices <= 19 THEN '10-19'
        ELSE                       '20+'
    END                                                     AS invoices_per_year,
    COUNT(*)                                                AS n_customers,
    round(100.0 * SUM(quantity) / SUM(SUM(quantity)) OVER (), 1)
                                                            AS pct_quantity,
    SUM(COUNT(*)) OVER ()                                   AS n_customers_total
FROM customer_year
GROUP BY invoices_per_year
ORDER BY MIN(n_invoices);
