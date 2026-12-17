-- =====================================================================
-- 02_clean.sql
-- 按 docs/01_explore_findings.md 的决策逐步清洗，每一步单独建表，
-- 最后汇总每一步删除了多少行、多少件、多少金额（cleaning_log）。
--
-- 输入：data/processed/raw_transactions.parquet（00_load_raw.sql 生成）
-- 输出：data/processed/clean_transactions.parquet  清洗后的销售明细（需求数据），含 is_low_price / is_huge_qty / is_bulk_outlier 三个标记
--       data/processed/cancellations.parquet       每一行取消单及其配对状态（退货分析、敏感性检查用）
--       outputs/cleaning_log.json                  每一步的行数 / 件数 / 金额，给网站和论文用
--
-- 运行：python analysis/run_sql.py sql/02_clean.sql
--
-- 清洗步骤（SQL 注释、表名 stepN_...、cleaning_log 的 step_no 用同一套编号）：
--   0 原始数据
--   1 去掉两个 sheet 的重叠部分
--   2 统一格式（不删行）
--   3 去掉完全重复的行
--   4 删除 24 小时内被全额取消的原订单
--   5 删除取消单（Invoice 以 C 开头）
--   6 删除其余数量 ≤ 0 的行（库存调整）
--   7 删除价格 ≤ 0 的行
--   8 删除非商品编码
--   之后只加标记、不删行：is_low_price、is_huge_qty、is_bulk_outlier（清仓式大单）
--
-- 步骤顺序有讲究：
--   先去重叠、统一格式，再去重（否则 85123a / 85123A 这种行去重时认不出来）；
--   先用取消单找到要删的原订单，再删取消单（否则取消单删了就没法配对了）。
-- =====================================================================


-- ---------------------------------------------------------------------
-- 可调参数（改这里就能做敏感性检查）
-- ---------------------------------------------------------------------
-- SET VARIABLE 是 DuckDB 的变量写法，读取用 getvariable('名字')。
-- MySQL 里对应 SET @cancel_window_hours = 24; 读取直接写 @cancel_window_hours。

-- 取消单配对窗口：原订单在取消前多少小时之内，才算"订单没成立"、原订单删除
SET VARIABLE cancel_window_hours = 24;

-- 清仓式大单标记的两个阈值（只标记，不删行）：
--   is_low_price：单价 < 该商品中位单价 × 0.3（不到中位价的三成，"骨折价"）
--   is_huge_qty ：单行数量 > 该商品周销量中位数 × 20
SET VARIABLE bulk_price_ratio = 0.3;
SET VARIABLE bulk_quantity_multiple = 20;


-- 第 0 步：原始数据
CREATE OR REPLACE TABLE step0_raw AS
SELECT *
FROM read_parquet('data/processed/raw_transactions.parquet');


-- 第 1 步：去掉两个 sheet 的重叠部分
-- 2010-12-01 至 12-09 的数据两个 sheet 各有一份（逐行相同，见 01_explore.sql 6d）。
-- 保留 Year 2010-2011 里的那份，删掉 Year 2009-2010 里 12 月 1 日以后的行。
CREATE OR REPLACE TABLE step1_no_overlap AS
SELECT *
FROM step0_raw
WHERE NOT (source_sheet = 'Year 2009-2010'
           AND invoice_date >= TIMESTAMP '2010-12-01');


-- 第 2 步：统一格式（不删行）
-- StockCode 转大写并去掉首尾空格：85123a → 85123A，'47503J ' → '47503J'
-- Description 去掉首尾空格：' WHITE CHERRY LIGHTS' → 'WHITE CHERRY LIGHTS'
CREATE OR REPLACE TABLE step2_normalized AS
SELECT
    source_sheet,
    invoice,
    upper(trim(stock_code))  AS stock_code,
    trim(description)        AS description,
    quantity,
    invoice_date,
    price,
    customer_id,
    country
FROM step1_no_overlap;


-- 第 3 步：去掉完全重复的行
-- 不是简单的 SELECT DISTINCT，而是 GROUP BY 所有列并记下每行原来有几份（duplicate_copies）。
-- 这样主分析用去重后的数据，敏感性检查时用 quantity × duplicate_copies 就能还原"保留重复"的版本，
-- 不用把整个清洗流程再写一遍。
--
-- line_id：给每一行一个编号，后面第 4 步要靠它精确指定删哪一行。
-- 排序键用上了全部 9 列：去重之后任意两行至少有一列不同，所以排序没有并列，
-- 每次重跑得到的 line_id 完全一样（检查 6 会验证）。
-- 如果只按 invoice_date, invoice, stock_code 排，有 22,761 行并列，编号每次可能不同。
CREATE OR REPLACE TABLE step3_deduplicated AS
SELECT
    row_number() OVER (
        ORDER BY invoice_date, invoice, stock_code, quantity, price,
                 customer_id, description, source_sheet, country
    ) AS line_id,
    *
FROM (
    SELECT
        *,
        COUNT(*) AS duplicate_copies
    FROM step2_normalized
    GROUP BY ALL
);


-- 第 4 步：删除"24 小时内被全额取消"的原订单
-- 配对条件：取消单（C 开头）和原订单是同一客户、同一商品、数量正好相反，且原订单在前、相隔不超过 24 小时。
-- 理由：24 小时内全额取消，说明订单没有成立（比如 80,995 件下错单，12 分钟后取消），不是真实需求。
-- 超过 24 小时的取消更像收货后的退货，下单那周的需求是真实发生过的，原订单保留。
--
-- 配对必须是"一对一"：一张取消单只能抵消一行原订单，一行原订单也只能被一张取消单抵消。
-- 例子：客户 12931 在 08:57 和 08:59 开了两张内容相同的发票 508095、508096，两小时后两张都被全额取消。
-- 如果每张取消单各自去找"离自己最近的原订单"，两张取消单都会找到 508096，508095 就被当成真实需求漏掉了。
--
-- 4a：先列出所有"候选对"（满足配对条件的 取消单 × 原订单 组合，一张取消单可能有好几个候选）
-- to_hours(n) 是 DuckDB 函数，把数字变成 n 小时的时间间隔；MySQL 写 INTERVAL n HOUR。
CREATE OR REPLACE TABLE cancel_candidate_pairs AS
SELECT
    original.line_id       AS original_line_id,
    original.invoice_date  AS original_time,
    cancel.line_id         AS cancel_line_id,
    cancel.invoice_date    AS cancel_time
FROM step3_deduplicated AS cancel
JOIN step3_deduplicated AS original
    ON  original.customer_id  = cancel.customer_id
    AND original.stock_code   = cancel.stock_code
    AND original.quantity     = -cancel.quantity
    AND original.invoice NOT LIKE 'C%'
    AND original.invoice_date <= cancel.invoice_date
    AND original.invoice_date >= cancel.invoice_date - to_hours(getvariable('cancel_window_hours'))
WHERE cancel.invoice LIKE 'C%';

-- 4b：一轮一轮地配对，每轮只确定"互相是对方首选"的组合
--   取消单的首选：时间上离它最近的原订单（下单时间最晚的那个）
--   原订单的首选：时间上离它最近的取消单（取消时间最早的那个）
-- 两边互为首选，就确定这一对，从候选里拿掉；剩下的取消单和原订单进入下一轮再配。
-- 每一轮至少能确定一对（候选里时间差最小的那一对一定互为首选），所以重复几轮就会配完。
--
-- 每轮的查询写成一个视图（VIEW）：视图在每次被查询时重新计算，
-- 所以同一句 INSERT 重复执行，每次看到的都是"去掉已配对之后"的候选。
-- QUALIFY 是 DuckDB 特有语法：对窗口函数的结果做过滤（MySQL 没有，要再套一层子查询，在外层 WHERE）。
-- 这里两个窗口函数都在同一批"剩余候选"上计算，两个都 = 1 就是"互为首选"。
CREATE OR REPLACE TABLE cancel_matched_pairs (
    original_line_id  BIGINT,
    cancel_line_id    BIGINT,
    match_round       INTEGER
);

CREATE OR REPLACE VIEW cancel_next_round AS
SELECT
    original_line_id,
    cancel_line_id
FROM cancel_candidate_pairs
WHERE cancel_line_id   NOT IN (SELECT cancel_line_id   FROM cancel_matched_pairs)
  AND original_line_id NOT IN (SELECT original_line_id FROM cancel_matched_pairs)
QUALIFY row_number() OVER (
            PARTITION BY cancel_line_id
            ORDER BY original_time DESC, original_line_id DESC
        ) = 1
    AND row_number() OVER (
            PARTITION BY original_line_id
            ORDER BY cancel_time, cancel_line_id
        ) = 1;

-- 同一句 INSERT 执行 8 轮。本数据第 5 轮之后就不再新增（检查 3 会打印每轮配上几对，
-- 检查 4 会确认最后已经没有可以再配的候选；如果将来数据变了、检查 4 不为 0，就多加几轮）。
INSERT INTO cancel_matched_pairs SELECT *, 1 FROM cancel_next_round;
INSERT INTO cancel_matched_pairs SELECT *, 2 FROM cancel_next_round;
INSERT INTO cancel_matched_pairs SELECT *, 3 FROM cancel_next_round;
INSERT INTO cancel_matched_pairs SELECT *, 4 FROM cancel_next_round;
INSERT INTO cancel_matched_pairs SELECT *, 5 FROM cancel_next_round;
INSERT INTO cancel_matched_pairs SELECT *, 6 FROM cancel_next_round;
INSERT INTO cancel_matched_pairs SELECT *, 7 FROM cancel_next_round;
INSERT INTO cancel_matched_pairs SELECT *, 8 FROM cancel_next_round;

-- 4c：删除配上的原订单
CREATE OR REPLACE TABLE step4_no_cancelled_orders AS
SELECT *
FROM step3_deduplicated
WHERE line_id NOT IN (SELECT original_line_id FROM cancel_matched_pairs);


-- 第 5 步：删除取消单（Invoice 以 C 开头）——客户行为
-- 取消单本身另存到 cancellations.parquet（见下面"保存结果"），不会丢失。
CREATE OR REPLACE TABLE step5_no_cancellations AS
SELECT *
FROM step4_no_cancelled_orders
WHERE invoice NOT LIKE 'C%';


-- 第 6 步：删除数量 ≤ 0 的其余行——仓库的库存调整（damaged、missing 等）
-- 和第 5 步分开统计，因为两者性质不同：第 5 步是客户取消，第 6 步是仓库操作。
CREATE OR REPLACE TABLE step6_no_adjustments AS
SELECT *
FROM step5_no_cancellations
WHERE quantity > 0;


-- 第 7 步：删除价格 ≤ 0 的行（赠品、坏账调整、价格缺失）
CREATE OR REPLACE TABLE step7_positive_price AS
SELECT *
FROM step6_no_adjustments
WHERE price > 0;


-- 第 8 步：删除非商品编码
-- 商品编码的格式是 5 位数字 + 可选字母（如 22041、79323P）。不符合的是邮费（POST、DOT）、
-- 手工调整（M）、手续费（BANK CHARGES、AMAZONFEE）、礼品券（GIFT_0001_*）等，
-- 以及销量极少的 DCGS* 网店编码。
-- regexp_matches 是 DuckDB 的正则函数，MySQL 对应 REGEXP / REGEXP_LIKE()。
CREATE OR REPLACE TABLE step8_products_only AS
SELECT *
FROM step7_positive_price
WHERE regexp_matches(stock_code, '^[0-9]{5}[A-Z]*$');


-- ---------------------------------------------------------------------
-- 标记：低价行、超大数量行、清仓式大单（只标记，不删行）
-- ---------------------------------------------------------------------
-- 例子：客户 13902 一共只有 5 张发票，单价 0.10 英镑左右，其中 21092 一行买了 12,480 件，
-- 占这个商品两年总销量的 97%。这种"清仓 / 一次性甩货"的单子是真实成交，不该删，
-- 但会把一个平时每周卖几十件的商品，在某一周变成"爆款"，严重扭曲需求的均值和波动。
-- 所以加标记，后面的需求特征和预测各跑"含 / 不含"两个版本。
--
-- 三列标记：
--   is_low_price     这一行的单价 < 该商品中位单价 × bulk_price_ratio
--   is_huge_qty      这一行的数量 > 该商品周销量中位数 × bulk_quantity_multiple
--                    （周销量只算有销量的周：补零的周不参与，否则间歇性商品中位数会是 0）
--   is_bulk_outlier  两条【同时】满足 = "清仓式大单"的主定义：价格极低 + 数量极大
--
-- 为什么主定义用 AND（两条都满足）而不是 OR（满足一条）：
--   只满足低价的，大多是一行几十件的小单，更像批发阶梯价（买得多单价低）或促销，是正常需求；
--   只满足大数量的，可能是大客户正常的大批进货。
--   两条同时满足才是"超低价一次性甩掉一大批"的清仓单。用 OR 会标掉约 9% 的销量，范围太大。
-- 分项标记都保留，敏感性分析可以按需要分别去掉。
--
-- 注意（前视）：两个中位数用的是【全样本】（2009-12 至 2011-12 全部清洗后数据），
-- 判断 2010 年的一行时也用到了 2011 年的价格和销量，属于轻微的前视。
-- 因此这一列只用作数据质量标记（决定敏感性分析里去掉哪些行），【不能】作为模型特征进入预测。
-- 中位数用的是主口径 quantity（去重后），包含没有客户 ID 的销量。

-- 每个商品的中位单价（按行算）
CREATE OR REPLACE TABLE product_median_price AS
SELECT
    stock_code,
    median(price) AS median_price
FROM step8_products_only
GROUP BY stock_code;

-- 每个商品的周销量中位数（只算有销量的周）
-- date_trunc('week', ...) 把时间截到所在周的周一。MySQL 写 DATE_SUB(date, INTERVAL WEEKDAY(date) DAY)。
-- median() 是 DuckDB 的中位数聚合函数，MySQL 没有内置中位数函数。
CREATE OR REPLACE TABLE product_median_weekly_quantity AS
SELECT
    stock_code,
    median(weekly_quantity) AS median_weekly_quantity
FROM (
    SELECT
        stock_code,
        date_trunc('week', invoice_date)  AS week_start,
        SUM(quantity)                     AS weekly_quantity
    FROM step8_products_only
    GROUP BY stock_code, week_start
)
GROUP BY stock_code;

CREATE OR REPLACE TABLE clean_flags AS
SELECT
    sales.*,
    sales.price < prices.median_price * getvariable('bulk_price_ratio')                   AS is_low_price,
    sales.quantity > weekly.median_weekly_quantity * getvariable('bulk_quantity_multiple') AS is_huge_qty
FROM step8_products_only AS sales
JOIN product_median_price AS prices
    ON prices.stock_code = sales.stock_code
JOIN product_median_weekly_quantity AS weekly
    ON weekly.stock_code = sales.stock_code;

CREATE OR REPLACE TABLE clean_flagged AS
SELECT
    *,
    is_low_price AND is_huge_qty AS is_bulk_outlier
FROM clean_flags;


-- ---------------------------------------------------------------------
-- 清洗日志：每一步剩多少行 / 件 / 金额，删了多少
-- ---------------------------------------------------------------------

-- 件数和金额的口径：主口径（去重后的 quantity，金额 = quantity × price），和清洗后数据的主分析一致。
--   第 0–2 步还没去重，每一行就是一份；第 3 步去重时合并掉的副本，记在第 3 步的 quantity_removed 里。
--   "保留重复"版本的行数另见 source_rows_after（= SUM(duplicate_copies)），方便和原始 1,067,371 行对账。
-- 注意符号：第 5 步删的是取消单、第 6 步删的是库存调整，这些行本身的数量是负数，
-- 所以这两步的 quantity_removed / revenue_removed 是负数（删掉负数，剩下的总量反而变大）。
-- 第 7 步的 revenue_removed 也是负数：被删的行里有负价格的坏账调整（Adjust bad debt）。
-- 这样每一步都满足：上一步的 after - 这一步的 removed = 这一步的 after。
-- 金额先把 price 转成 DECIMAL（定点小数）再相乘求和，结果是精确值，不会出现 0.30000000004 或 -0.0。
-- MySQL 也有 DECIMAL 类型，写法相同。
CREATE OR REPLACE TABLE cleaning_log AS
WITH step_counts AS (
    SELECT 0 AS step_no, 'raw data' AS step,
           COUNT(*) AS rows_after,
           COUNT(*) AS source_rows_after,
           SUM(quantity) AS quantity_after,
           SUM(quantity * CAST(price AS DECIMAL(12, 3))) AS revenue_after
    FROM step0_raw
    UNION ALL
    SELECT 1, 'remove sheet overlap (2010-12-01 to 12-09)',
           COUNT(*), COUNT(*), SUM(quantity), SUM(quantity * CAST(price AS DECIMAL(12, 3)))
    FROM step1_no_overlap
    UNION ALL
    SELECT 2, 'normalize stock_code / description (no rows removed)',
           COUNT(*), COUNT(*), SUM(quantity), SUM(quantity * CAST(price AS DECIMAL(12, 3)))
    FROM step2_normalized
    UNION ALL
    SELECT 3, 'remove exact duplicates',
           COUNT(*), SUM(duplicate_copies), SUM(quantity), SUM(quantity * CAST(price AS DECIMAL(12, 3)))
    FROM step3_deduplicated
    UNION ALL
    SELECT 4, 'remove orders fully cancelled within 24h (one-to-one matching)',
           COUNT(*), SUM(duplicate_copies), SUM(quantity), SUM(quantity * CAST(price AS DECIMAL(12, 3)))
    FROM step4_no_cancelled_orders
    UNION ALL
    SELECT 5, 'remove cancellation invoices (C...)',
           COUNT(*), SUM(duplicate_copies), SUM(quantity), SUM(quantity * CAST(price AS DECIMAL(12, 3)))
    FROM step5_no_cancellations
    UNION ALL
    SELECT 6, 'remove other quantity <= 0 (stock adjustments)',
           COUNT(*), SUM(duplicate_copies), SUM(quantity), SUM(quantity * CAST(price AS DECIMAL(12, 3)))
    FROM step6_no_adjustments
    UNION ALL
    SELECT 7, 'remove price <= 0',
           COUNT(*), SUM(duplicate_copies), SUM(quantity), SUM(quantity * CAST(price AS DECIMAL(12, 3)))
    FROM step7_positive_price
    UNION ALL
    SELECT 8, 'remove non-product stock codes',
           COUNT(*), SUM(duplicate_copies), SUM(quantity), SUM(quantity * CAST(price AS DECIMAL(12, 3)))
    FROM step8_products_only
)
SELECT
    step_no,
    step,
    rows_after,
    -- LAG 取上一步的值（MySQL 8 也支持），第 0 步没有上一步，用 COALESCE 记为 0
    COALESCE(LAG(rows_after) OVER (ORDER BY step_no) - rows_after, 0)  AS rows_removed,
    round(100.0 * rows_after / FIRST_VALUE(rows_after) OVER (ORDER BY step_no), 2)
                                                                        AS pct_of_raw_remaining,
    -- 把去重时合并的副本也算上的行数（敏感性检查"保留重复"的版本用这个口径）
    CAST(source_rows_after AS BIGINT)                                   AS source_rows_after,
    -- 件数（DuckDB 里整数 SUM 的结果是 HUGEINT 128 位整数，转成 BIGINT 方便写 JSON；MySQL 的 SUM 返回 DECIMAL）
    CAST(quantity_after AS BIGINT)                                      AS quantity_after,
    CAST(COALESCE(LAG(quantity_after) OVER (ORDER BY step_no) - quantity_after, 0) AS BIGINT)
                                                                        AS quantity_removed,
    round(revenue_after, 2)                                             AS revenue_after,
    round(COALESCE(LAG(revenue_after) OVER (ORDER BY step_no) - revenue_after, 0), 2)
                                                                        AS revenue_removed
FROM step_counts
ORDER BY step_no;

-- 清洗日志
SELECT *
FROM cleaning_log;


-- ---------------------------------------------------------------------
-- 取消单明细：每一行取消单（Invoice 以 C 开头）及其配对状态
-- ---------------------------------------------------------------------
-- 取消单在第 5 步被删掉，但它们是"退货 / 取消"信息，CLAUDE.md 要求单独统计，所以另存一份。
-- 来源是第 3 步（去重叠、统一格式、去重之后）的数据，包括非商品编码和没有客户 ID 的取消单
-- （用 is_product_code 和 customer_id 自己筛选）。
--
-- match_status：
--   matched_24h    第 4 步一对一配上的（原订单已删除）
--   matched_later  没在 24 小时内配上，但能找到更早（超过 24 小时）的同客户、同商品、同数量原订单，
--                  一般是收货后的退货；这里只看"存在没有被第 4 步用掉的原订单"，不再做一对一
--   unmatched      找不到对应的原订单（部分取消、数量不同、原订单在数据开始之前、没有客户 ID 等）
CREATE OR REPLACE TABLE cancellations AS
SELECT
    cancel.line_id,
    cancel.invoice,
    cancel.customer_id,
    cancel.stock_code,
    regexp_matches(cancel.stock_code, '^[0-9]{5}[A-Z]*$')        AS is_product_code,
    cancel.invoice_date,
    CAST(date_trunc('week', cancel.invoice_date) AS DATE)         AS week_start,
    cancel.quantity,
    cancel.price,
    round(cancel.quantity * cancel.price, 2)                      AS revenue,
    cancel.duplicate_copies,
    pairs.original_line_id                                        AS matched_original_line_id,
    CASE
        WHEN pairs.cancel_line_id IS NOT NULL THEN 'matched_24h'
        -- EXISTS：只要能找到一行满足条件的原订单就算（MySQL 写法相同）
        WHEN EXISTS (
            SELECT 1
            FROM step3_deduplicated AS original
            WHERE original.customer_id  = cancel.customer_id
              AND original.stock_code   = cancel.stock_code
              AND original.quantity     = -cancel.quantity
              AND original.invoice NOT LIKE 'C%'
              AND original.invoice_date < cancel.invoice_date - to_hours(getvariable('cancel_window_hours'))
              AND original.line_id NOT IN (SELECT original_line_id FROM cancel_matched_pairs)
        ) THEN 'matched_later'
        ELSE 'unmatched'
    END                                                           AS match_status
FROM step3_deduplicated AS cancel
LEFT JOIN cancel_matched_pairs AS pairs
    ON pairs.cancel_line_id = cancel.line_id
WHERE cancel.invoice LIKE 'C%';


-- ---------------------------------------------------------------------
-- 保存结果
-- ---------------------------------------------------------------------

COPY (
    SELECT
        line_id,
        invoice,
        stock_code,
        description,
        quantity,
        invoice_date,
        price,
        customer_id,
        country,
        duplicate_copies,
        is_low_price,
        is_huge_qty,
        is_bulk_outlier
    FROM clean_flagged
    ORDER BY line_id
) TO 'data/processed/clean_transactions.parquet' (FORMAT parquet);

COPY (
    SELECT *
    FROM cancellations
    ORDER BY line_id
) TO 'data/processed/cancellations.parquet' (FORMAT parquet);

-- ARRAY true：输出成一个 JSON 数组 [ {...}, {...} ]，前端可以直接读取
COPY cleaning_log TO 'outputs/cleaning_log.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 检查
-- ---------------------------------------------------------------------

-- 检查 1：第 2 步统一格式影响了多少个编码（原来不同、统一后合并的）
SELECT
    COUNT(DISTINCT stock_code)                   AS n_codes_before,
    COUNT(DISTINCT upper(trim(stock_code)))      AS n_codes_after
FROM step1_no_overlap;

-- 检查 2：第 4 步配对到的取消单，按数量排序（应包含 80,995 和 74,215 两笔）
SELECT
    original.invoice        AS original_invoice,
    cancel.invoice          AS cancel_invoice,
    original.stock_code,
    original.quantity,
    date_diff('minute', original.invoice_date, cancel.invoice_date) AS minutes_between
FROM cancel_matched_pairs AS pair
JOIN step3_deduplicated AS original ON original.line_id = pair.original_line_id
JOIN step3_deduplicated AS cancel   ON cancel.line_id   = pair.cancel_line_id
ORDER BY original.quantity DESC
LIMIT 10;

-- 检查 3：第 4 步每一轮配上了几对（后面几轮应该是 0，说明已经收敛）
SELECT
    rounds.match_round,
    COUNT(pairs.cancel_line_id) AS n_pairs_matched
FROM range(1, 9) AS rounds(match_round)
LEFT JOIN cancel_matched_pairs AS pairs
    ON pairs.match_round = rounds.match_round
GROUP BY rounds.match_round
ORDER BY rounds.match_round;
-- range(1, 9) 是 DuckDB 的表函数，生成 1 到 8 的整数（不含 9）；MySQL 8 要用递归 CTE 生成。

-- 检查 4：一对一和配完的验证（四个数都应该是 0）
--   n_original_used_twice  被两张以上取消单使用的原订单行数
--   n_cancel_used_twice    配上两行以上原订单的取消单行数
--   n_bad_pairs            配上的组合里，有不在候选对里的（不满足配对条件）
--   n_pairs_still_possible 剩下的取消单和原订单之间还能组成的候选对（> 0 说明轮数不够）
SELECT
    (SELECT COUNT(*) FROM (SELECT original_line_id FROM cancel_matched_pairs
                           GROUP BY original_line_id HAVING COUNT(*) > 1))   AS n_original_used_twice,
    (SELECT COUNT(*) FROM (SELECT cancel_line_id FROM cancel_matched_pairs
                           GROUP BY cancel_line_id HAVING COUNT(*) > 1))     AS n_cancel_used_twice,
    (SELECT COUNT(*) FROM cancel_matched_pairs AS pairs
     WHERE NOT EXISTS (SELECT 1 FROM cancel_candidate_pairs AS candidates
                       WHERE candidates.original_line_id = pairs.original_line_id
                         AND candidates.cancel_line_id   = pairs.cancel_line_id)) AS n_bad_pairs,
    (SELECT COUNT(*) FROM cancel_next_round)                                 AS n_pairs_still_possible;

-- 检查 5：第 4 步的规模：候选对、配上的对数、删掉的原订单行数和件数
-- 一对一之后，配对数 = 删除行数。候选对比配对数多，是因为一张取消单可能有好几个候选原订单。
SELECT
    (SELECT COUNT(*) FROM cancel_candidate_pairs)                     AS n_candidate_pairs,
    (SELECT COUNT(DISTINCT cancel_line_id) FROM cancel_candidate_pairs) AS n_cancels_with_candidate,
    (SELECT COUNT(*) FROM cancel_matched_pairs)                       AS n_pairs,
    COUNT(*)                                                          AS n_original_lines_removed,
    SUM(quantity)                                                     AS total_quantity_removed
FROM step3_deduplicated
WHERE line_id IN (SELECT original_line_id FROM cancel_matched_pairs);

-- 检查 6：已知例子——客户 12931 的发票 508095 和 508096 内容相同、都被全额取消，两张都应被删除
SELECT
    original.invoice,
    COUNT(*)                                                       AS n_lines,
    COUNT(*) FILTER (WHERE original.line_id IN
                     (SELECT original_line_id FROM cancel_matched_pairs)) AS n_lines_removed
FROM step3_deduplicated AS original
WHERE original.customer_id = 12931
  AND original.invoice IN ('508095', '508096')
GROUP BY original.invoice
ORDER BY original.invoice;

-- 检查 7：取消单的配对状态（行数、件数）
SELECT
    match_status,
    COUNT(*)            AS n_cancel_lines,
    SUM(quantity)       AS total_quantity,
    round(SUM(revenue), 2) AS total_revenue,
    COUNT(*) FILTER (WHERE customer_id IS NULL) AS n_no_customer
FROM cancellations
GROUP BY match_status
ORDER BY match_status;

-- 检查 8：清洗后的数据概况
SELECT
    COUNT(*)                         AS n_rows,
    MIN(invoice_date)                AS first_date,
    MAX(invoice_date)                AS last_date,
    COUNT(DISTINCT invoice)          AS n_invoices,
    COUNT(DISTINCT stock_code)       AS n_products,
    COUNT(DISTINCT customer_id)      AS n_customers,
    MIN(quantity)                    AS min_quantity,
    MIN(price)                       AS min_price
FROM clean_flagged;

-- 检查 9：销量、销售额，以及没有客户 ID 的部分占多少
-- 行数占比和销量占比差别很大时，说明匿名顾客的订单比较小
SELECT
    SUM(quantity)                    AS total_quantity,
    round(SUM(quantity * price), 2)  AS total_revenue,
    round(100.0 * COUNT(*) FILTER (WHERE customer_id IS NULL) / COUNT(*), 2)
                                     AS pct_rows_no_customer,
    round(100.0 * SUM(quantity) FILTER (WHERE customer_id IS NULL) / SUM(quantity), 2)
                                     AS pct_quantity_no_customer,
    round(100.0 * SUM(quantity * price) FILTER (WHERE customer_id IS NULL) / SUM(quantity * price), 2)
                                     AS pct_revenue_no_customer
FROM clean_flagged;

-- 检查 10：line_id 不重复、排序键没有并列，且每行至少 1 份
-- 排序键没有并列 = 9 列组合的不同值个数等于行数（这样 line_id 每次重跑都一样）
SELECT
    (SELECT COUNT(*) FROM step3_deduplicated)                          AS n_rows_step3,
    (SELECT COUNT(*) FROM (SELECT DISTINCT invoice_date, invoice, stock_code, quantity, price,
                                           customer_id, description, source_sheet, country
                           FROM step3_deduplicated))                   AS n_distinct_sort_keys,
    COUNT(*) = COUNT(DISTINCT line_id)  AS line_id_unique,
    MIN(duplicate_copies)               AS min_copies,
    MAX(duplicate_copies)               AS max_copies,
    SUM(duplicate_copies - 1)           AS n_duplicate_rows_kept_for_sensitivity
FROM clean_flagged;

-- 检查 11：两条分项规则的交叉表（行数、件数、销售额、商品数）
SELECT
    is_low_price,
    is_huge_qty,
    COUNT(*)                            AS n_rows,
    SUM(quantity)                       AS total_quantity,
    round(SUM(quantity * price), 2)     AS total_revenue,
    COUNT(DISTINCT stock_code)          AS n_products
FROM clean_flagged
GROUP BY ALL
ORDER BY ALL;

-- 检查 12：三列标记各自的规模（行数、件数及占总销量 / 销售额的比例、涉及商品数）
-- UNPIVOT 是 DuckDB 语法：把三列"转"成三行（每行一个标记名 + 它的值），MySQL 要用三个 SELECT 再 UNION ALL
WITH flags_long AS (
    UNPIVOT clean_flagged
    ON is_low_price, is_huge_qty, is_bulk_outlier
    INTO NAME flag_name VALUE flag_value
)
SELECT
    flag_name,
    COUNT(*) FILTER (WHERE flag_value)                                         AS n_rows_flagged,
    SUM(quantity) FILTER (WHERE flag_value)                                    AS quantity_flagged,
    round(100.0 * SUM(quantity) FILTER (WHERE flag_value) / SUM(quantity), 2)  AS pct_quantity_flagged,
    round(100.0 * SUM(quantity * price) FILTER (WHERE flag_value) / SUM(quantity * price), 2)
                                                                               AS pct_revenue_flagged,
    COUNT(DISTINCT stock_code) FILTER (WHERE flag_value)                       AS n_products_flagged
FROM flags_long
GROUP BY flag_name
ORDER BY n_rows_flagged DESC;

-- 检查 13：已知例子——客户 13902 的 21092 / 37410 大单应满足两条规则，is_bulk_outlier = true
SELECT
    sales.invoice,
    sales.stock_code,
    sales.quantity,
    sales.price,
    prices.median_price,
    weekly.median_weekly_quantity,
    sales.is_low_price,
    sales.is_huge_qty,
    sales.is_bulk_outlier
FROM clean_flagged AS sales
JOIN product_median_price AS prices
    ON prices.stock_code = sales.stock_code
JOIN product_median_weekly_quantity AS weekly
    ON weekly.stock_code = sales.stock_code
WHERE sales.customer_id = 13902
  AND sales.stock_code IN ('21092', '37410')
ORDER BY sales.stock_code, sales.quantity DESC;
