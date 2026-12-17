-- =====================================================================
-- 05_basket.sql
-- 购物篮分析（关联规则）：哪些商品经常出现在同一张订单里？
--
-- 三个指标（以"买了 A → 也买 B"为例）：
--   support    支持度：同时包含 A 和 B 的订单 / 全部订单。这个组合有多常见。
--   confidence 置信度：同时包含 A 和 B 的订单 / 包含 A 的订单。买了 A 的人里，有多少也买了 B。
--   lift       提升度：confidence / (包含 B 的订单 / 全部订单)。
--              = 1 说明 A 和 B 互不相关；> 1 说明一起出现的次数比"随机碰到"多。
--
-- 输入：data/processed/clean_transactions.parquet
-- 输出：outputs/basket_rules.json  关联规则（按 lift 排序）
--
-- 运行：python analysis/run_sql.py sql/05_basket.sql
--
-- 这里用全部订单（包括没有客户 ID 的），因为"哪些商品一起买"不需要知道是谁买的。
-- =====================================================================

CREATE OR REPLACE VIEW sales AS
SELECT *
FROM read_parquet('data/processed/clean_transactions.parquet');


-- 每个商品一个名字：同一个编码可能有好几种描述写法，取出现次数最多的那个。
-- mode() 是 DuckDB 的"众数"聚合函数，MySQL 没有，要先 GROUP BY 计数再取最大。
CREATE OR REPLACE TABLE product_names AS
SELECT
    stock_code,
    mode(description) AS product_name
FROM sales
GROUP BY stock_code;


-- 第 1 步：订单 × 商品（同一张订单里一个商品出现多行，只算一次）
CREATE OR REPLACE TABLE invoice_items AS
SELECT DISTINCT
    invoice,
    stock_code
FROM sales;


-- 第 2 步：每个商品出现在多少张订单里
CREATE OR REPLACE TABLE item_counts AS
SELECT
    stock_code,
    COUNT(*) AS n_invoices
FROM invoice_items
GROUP BY stock_code;


-- 第 3 步：只保留"常见商品"——至少出现在 1% 的订单里
-- 原理（Apriori 性质）：如果 A 本身就很少出现，"A 和 B 一起出现"只会更少，
-- 所以先把不常见的商品排除掉，再去两两配对，可以少算很多组合。
CREATE OR REPLACE TABLE frequent_items AS
SELECT
    stock_code,
    n_invoices
FROM item_counts
WHERE n_invoices >= 0.01 * (SELECT COUNT(DISTINCT invoice) FROM invoice_items);


-- （// 是 DuckDB 的整数除法，结果取整；MySQL 对应 DIV）
-- 第 4 步：常见商品两两配对，数一数同时出现在多少张订单里
-- a.stock_code < b.stock_code：每对只算一次（A-B 和 B-A 是同一对），也排除了自己和自己配对
CREATE OR REPLACE TABLE pair_counts AS
SELECT
    a.stock_code  AS item_a,
    b.stock_code  AS item_b,
    COUNT(*)      AS n_together
FROM invoice_items AS a
JOIN invoice_items AS b
    ON  a.invoice = b.invoice
    AND a.stock_code < b.stock_code
WHERE a.stock_code IN (SELECT stock_code FROM frequent_items)
  AND b.stock_code IN (SELECT stock_code FROM frequent_items)
GROUP BY a.stock_code, b.stock_code;


-- 第 5 步：算三个指标，生成两个方向的规则（A → B 和 B → A 的置信度不同）
-- 只保留支持度 ≥ 1% 的组合，避免偶然凑在一起的小样本组合
CREATE OR REPLACE TABLE basket_rules AS
WITH totals AS (
    SELECT COUNT(DISTINCT invoice) AS n_invoices_total
    FROM invoice_items
),
directed_pairs AS (
    SELECT item_a AS antecedent, item_b AS consequent, n_together FROM pair_counts
    UNION ALL
    SELECT item_b AS antecedent, item_a AS consequent, n_together FROM pair_counts
)
SELECT
    pairs.antecedent,
    antecedent_names.product_name                                        AS antecedent_name,
    pairs.consequent,
    consequent_names.product_name                                        AS consequent_name,
    pairs.n_together,
    round(pairs.n_together / totals.n_invoices_total, 4)                 AS support,
    round(pairs.n_together / antecedent_counts.n_invoices, 4)            AS confidence,
    round(
        (pairs.n_together / antecedent_counts.n_invoices)
        / (consequent_counts.n_invoices / totals.n_invoices_total),
        2
    )                                                                    AS lift
FROM directed_pairs AS pairs
CROSS JOIN totals
JOIN frequent_items AS antecedent_counts ON antecedent_counts.stock_code = pairs.antecedent
JOIN frequent_items AS consequent_counts ON consequent_counts.stock_code = pairs.consequent
JOIN product_names  AS antecedent_names  ON antecedent_names.stock_code  = pairs.antecedent
JOIN product_names  AS consequent_names  ON consequent_names.stock_code  = pairs.consequent
WHERE pairs.n_together >= 0.01 * totals.n_invoices_total;


-- 保存结果
COPY (
    SELECT *
    FROM basket_rules
    ORDER BY lift DESC, confidence DESC, antecedent, consequent  -- 加上商品编码，让并列的规则顺序固定，每次重跑输出相同
) TO 'outputs/basket_rules.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 查看结果
-- ---------------------------------------------------------------------

-- 1. 规模：订单数、商品数、常见商品数、满足条件的商品对和规则数
SELECT
    (SELECT COUNT(DISTINCT invoice) FROM invoice_items)  AS n_invoices,
    (SELECT COUNT(*) FROM item_counts)                   AS n_products,
    (SELECT COUNT(*) FROM frequent_items)                AS n_frequent_products,
    (SELECT COUNT(*) FROM basket_rules) // 2             AS n_pairs,
    (SELECT COUNT(*) FROM basket_rules)                  AS n_rules;

-- 2. 每张订单平均有几个不同商品（批发订单通常很大）
SELECT
    round(AVG(n_items), 1)               AS avg_items_per_invoice,
    quantile_cont(n_items, 0.5)          AS median_items_per_invoice
FROM (
    SELECT invoice, COUNT(*) AS n_items
    FROM invoice_items
    GROUP BY invoice
);

-- 3. 提升度最高的 15 条规则
SELECT
    antecedent_name,
    consequent_name,
    support,
    confidence,
    lift
FROM basket_rules
ORDER BY lift DESC, confidence DESC, antecedent, consequent  -- 加上商品编码，让并列的规则顺序固定，每次重跑输出相同
LIMIT 15;

-- 4. 置信度最高的 15 条规则
SELECT
    antecedent_name,
    consequent_name,
    support,
    confidence,
    lift
FROM basket_rules
ORDER BY confidence DESC, lift DESC
LIMIT 15;

-- 5. 提升度分布：大部分商品对是不是都 > 1（批发大单会让很多商品"碰巧"一起出现）
SELECT
    COUNT(*) // 2                               AS n_pairs,
    MIN(lift)                                   AS min_lift,
    quantile_cont(lift, 0.5)                    AS median_lift,
    MAX(lift)                                   AS max_lift,
    COUNT(*) FILTER (WHERE lift < 1) // 2       AS n_pairs_lift_below_1
FROM basket_rules;
