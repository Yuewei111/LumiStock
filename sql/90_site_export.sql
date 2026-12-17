-- =====================================================================
-- 90_site_export.sql
-- 给网站导出数据。不做新的分析判断，只把 02–06 已经算好的结果
-- 整理成网页直接能用的小 JSON 文件，放在 outputs/site/ 下。
--
-- 为什么单独写一个文件：
--   网站上的每个数字都必须来自真实运行结果（CLAUDE.md 第 7 节）。
--   把"网页要用的数字"集中在这里算，网页里就不用写死任何数字；
--   文件末尾的检查会重新算出 CLAUDE.md 第 8 节记录的关键数字，方便核对。
--
-- 输入：data/processed/ 下的 parquet（00、02、03、06 生成），
--       outputs/ 下的 JSON（03、04、05 生成）
-- 输出：outputs/site/*.json（每个文件的用途见各段注释）
-- 前置：先依次运行 00、02、03、04、05、06
--
-- 运行：python analysis/run_sql.py sql/90_site_export.sql
-- =====================================================================

-- 预热期结束日不在这里重新写一遍，而是从 06 的周历里读出来：
-- 第一个"不在预热期"的周，就是预热期结束后的第一周（2010-05-31）。
CREATE OR REPLACE VIEW week_calendar AS
SELECT *
FROM read_parquet('data/processed/week_calendar.parquet');

SET VARIABLE warmup_end = (
    SELECT MIN(week_start)
    FROM week_calendar
    WHERE NOT is_warmup
);

CREATE OR REPLACE VIEW raw_lines AS
SELECT *
FROM read_parquet('data/processed/raw_transactions.parquet');

CREATE OR REPLACE VIEW clean_lines AS
SELECT *
FROM read_parquet('data/processed/clean_transactions.parquet');

CREATE OR REPLACE VIEW customer_weeks AS
SELECT *
FROM read_parquet('data/processed/customer_week_segments.parquet');

CREATE OR REPLACE VIEW product_week_panel AS
SELECT *
FROM read_parquet('data/processed/product_week_panel.parquet');

CREATE OR REPLACE VIEW cancellations AS
SELECT *
FROM read_parquet('data/processed/cancellations.parquet');


-- ---------------------------------------------------------------------
-- 1. facts.json：数据集概况（网页开头的"数据清单"）
-- ---------------------------------------------------------------------
-- 两个 sheet 重叠的日期范围：2009-2010 那个 sheet 里，
-- 晚于 2010-2011 sheet 第一天的部分，就是重复导出的那几天。
COPY (
    WITH raw_summary AS (
        SELECT
            COUNT(*)                     AS raw_rows,
            MIN(invoice_date)::DATE      AS first_date,
            MAX(invoice_date)::DATE      AS last_date
        FROM raw_lines
    ),
    sheet_overlap AS (
        SELECT
            MIN(invoice_date)::DATE      AS overlap_start,
            MAX(invoice_date)::DATE      AS overlap_end
        FROM raw_lines
        WHERE source_sheet = 'Year 2009-2010'
          AND invoice_date >= (SELECT MIN(invoice_date)
                               FROM raw_lines
                               WHERE source_sheet = 'Year 2010-2011')
    ),
    clean_summary AS (
        SELECT
            COUNT(*)                                   AS clean_rows,
            SUM(quantity)                              AS clean_units,
            round(SUM(quantity * price), 2)            AS clean_revenue,
            COUNT(DISTINCT stock_code)                 AS n_products,
            COUNT(DISTINCT customer_id)                AS n_customers,
            COUNT(DISTINCT invoice)                    AS n_invoices,
            COUNT(DISTINCT country)                    AS n_countries,
            round(100.0 * COUNT(*) FILTER (WHERE customer_id IS NULL) / COUNT(*), 2)
                AS pct_rows_no_customer_id,
            round(100.0 * SUM(quantity) FILTER (WHERE customer_id IS NULL) / SUM(quantity), 2)
                AS pct_units_no_customer_id,
            round(100.0 * SUM(quantity * price) FILTER (WHERE customer_id IS NULL)
                  / SUM(quantity * price), 2)
                AS pct_revenue_no_customer_id
        FROM clean_lines
    )
    SELECT
        raw_summary.*,
        sheet_overlap.*,
        clean_summary.*,
        round(100.0 * clean_summary.clean_rows / raw_summary.raw_rows, 2)  AS pct_rows_kept,
        getvariable('warmup_end')                                          AS warmup_end
    FROM raw_summary, sheet_overlap, clean_summary
) TO 'outputs/site/facts.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 2. cancelled_orders.json：第 4 步删掉的最大几笔"下错单"
-- ---------------------------------------------------------------------
-- cancellations.parquet 里 match_status = 'matched_24h' 的取消单，
-- 是 24 小时内被同客户、同商品、同数量全额取消的原订单。
-- 原订单在第 4 步已经删掉了，这里回到原始数据里把它找出来，
-- 只是为了在网页上显示"下单时间"和"隔了几分钟取消"。
-- 配对条件和 02 第 4 步相同；同时满足的原订单取离取消单最近的一张。
COPY (
    WITH biggest_cancellations AS (
        SELECT
            invoice        AS cancel_invoice,
            customer_id,
            stock_code,
            invoice_date   AS cancel_time,
            -quantity      AS units
        FROM cancellations
        WHERE match_status = 'matched_24h'
          AND is_product_code
        ORDER BY quantity, invoice
        LIMIT 5
    )
    SELECT
        biggest.stock_code,
        originals.description,
        biggest.units,
        originals.price                                           AS unit_price,
        originals.invoice                                         AS original_invoice,
        originals.invoice_date                                    AS order_time,
        biggest.cancel_invoice,
        biggest.cancel_time,
        date_diff('minute', originals.invoice_date, biggest.cancel_time)  AS minutes_until_cancelled
    FROM biggest_cancellations AS biggest
    JOIN raw_lines AS originals
        ON  originals.customer_id = biggest.customer_id
        AND upper(trim(originals.stock_code)) = biggest.stock_code
        AND originals.quantity = biggest.units
        AND NOT originals.invoice LIKE 'C%'
        AND originals.invoice_date BETWEEN biggest.cancel_time - INTERVAL 24 HOUR
                                       AND biggest.cancel_time
    -- QUALIFY：DuckDB 对窗口函数结果过滤的写法（MySQL 要套一层子查询）
    QUALIFY row_number() OVER (
        PARTITION BY biggest.cancel_invoice, biggest.stock_code
        ORDER BY originals.invoice_date DESC, originals.invoice
    ) = 1
    ORDER BY biggest.units DESC
) TO 'outputs/site/cancelled_orders.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 3. bulk_examples.json：被标为"清仓式大单"（is_bulk_outlier）的最大几行
-- ---------------------------------------------------------------------
-- 两个中位数的定义和 02 完全相同：按行的中位单价、按周（只算有销量的周）的周销量中位数，
-- 都用全部清洗后数据。02 把它们存成了标记，这里重新算一遍只是为了在网页上解释
-- "为什么这一行被标记"。
COPY (
    WITH median_price AS (
        SELECT
            stock_code,
            median(price) AS median_price
        FROM clean_lines
        GROUP BY stock_code
    ),
    median_weekly_units AS (
        SELECT
            stock_code,
            median(weekly_units) AS median_weekly_units
        FROM (
            SELECT
                stock_code,
                date_trunc('week', invoice_date)  AS week_start,
                SUM(quantity)                     AS weekly_units
            FROM clean_lines
            GROUP BY stock_code, week_start
        )
        GROUP BY stock_code
    )
    SELECT
        lines.stock_code,
        lines.description,
        lines.invoice_date::DATE          AS order_date,
        lines.quantity                    AS units,
        lines.price                       AS unit_price,
        median_price.median_price,
        median_weekly_units.median_weekly_units
    FROM clean_lines AS lines
    JOIN median_price        USING (stock_code)
    JOIN median_weekly_units USING (stock_code)
    WHERE lines.is_bulk_outlier
    ORDER BY lines.quantity DESC, lines.line_id
    LIMIT 5
) TO 'outputs/site/bulk_examples.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 4. bulk_flags.json：三个大单标记各自的规模（对应 02 的检查 12）
-- ---------------------------------------------------------------------
-- UNPIVOT 把三列标记"竖起来"变成三行，方便统一汇总（MySQL 要写三段 UNION ALL）
COPY (
    WITH flags AS (
        UNPIVOT (
            SELECT line_id, quantity, price, stock_code, is_low_price, is_huge_qty, is_bulk_outlier
            FROM clean_lines
        )
        ON is_low_price, is_huge_qty, is_bulk_outlier
        INTO NAME flag VALUE is_flagged
    )
    SELECT
        flag,
        COUNT(*) FILTER (WHERE is_flagged)                       AS n_rows,
        SUM(quantity) FILTER (WHERE is_flagged)                  AS units,
        round(100.0 * SUM(quantity) FILTER (WHERE is_flagged) / SUM(quantity), 2)
            AS pct_units,
        round(100.0 * SUM(quantity * price) FILTER (WHERE is_flagged) / SUM(quantity * price), 2)
            AS pct_revenue,
        COUNT(DISTINCT stock_code) FILTER (WHERE is_flagged)     AS n_products
    FROM flags
    GROUP BY flag
    ORDER BY flag
) TO 'outputs/site/bulk_flags.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 5. week_calendar.json：106 周的周历（网页上的"时间轴"色带）
-- ---------------------------------------------------------------------
COPY (
    SELECT *
    FROM week_calendar
    ORDER BY week_start
) TO 'outputs/site/week_calendar.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 6. weekly_segments.json：每周各类客户的销量（"谁在买"的堆叠面积图）
-- ---------------------------------------------------------------------
-- 03 输出的 segment_weekly_summary.json 只有"有交易的周"，停业周没有行。
-- 这里按 06 的周历补全：每周四类客户都有一个值，没有就是 0；
-- 停业周记为 NULL（不是 0），图上画成断开；首末两周带 is_edge_week 标记，网页上不画。
-- 另加一列 new_bulk_units：这一周新客买的清仓式大单件数，用来解释新客占比突然变高的周。
COPY (
    WITH weekly AS (
        SELECT
            CAST(week_start AS DATE)  AS week_start,
            segment,
            quantity
        FROM read_json_auto('outputs/segment_weekly_summary.json')
    ),
    -- 长表变宽表：一周一行，四类客户各一列
    weekly_wide AS (
        SELECT
            week_start,
            SUM(quantity) FILTER (WHERE segment = 'high_frequency')  AS high_frequency_units,
            SUM(quantity) FILTER (WHERE segment = 'repeat')          AS repeat_units,
            SUM(quantity) FILTER (WHERE segment = 'new')             AS new_units,
            SUM(quantity) FILTER (WHERE segment = 'unknown')         AS unknown_units
        FROM weekly
        GROUP BY week_start
    ),
    -- 每周新客买的清仓式大单：销售明细按"下单客户在那一周属于哪一类"归类
    weekly_new_bulk AS (
        SELECT
            weeks.week_start,
            SUM(lines.quantity) AS new_bulk_units
        FROM clean_lines AS lines
        JOIN customer_weeks AS weeks
            ON  weeks.customer_id = lines.customer_id
            AND weeks.week_start = CAST(date_trunc('week', lines.invoice_date) AS DATE)
        WHERE lines.is_bulk_outlier
          AND weeks.segment = 'new'
        GROUP BY weeks.week_start
    )
    SELECT
        calendar.week_start,
        calendar.is_warmup,
        calendar.is_store_closed,
        calendar.is_partial_week,
        calendar.is_edge_week,
        CASE WHEN calendar.is_store_closed THEN NULL
             ELSE COALESCE(wide.high_frequency_units, 0) END   AS high_frequency,
        CASE WHEN calendar.is_store_closed THEN NULL
             ELSE COALESCE(wide.repeat_units, 0) END           AS repeat,
        CASE WHEN calendar.is_store_closed THEN NULL
             ELSE COALESCE(wide.new_units, 0) END              AS new,
        CASE WHEN calendar.is_store_closed THEN NULL
             ELSE COALESCE(wide.unknown_units, 0) END          AS unknown,
        CASE WHEN calendar.is_store_closed THEN NULL
             ELSE COALESCE(new_bulk.new_bulk_units, 0) END     AS new_bulk_units
    FROM week_calendar AS calendar
    LEFT JOIN weekly_wide AS wide
        ON wide.week_start = calendar.week_start
    LEFT JOIN weekly_new_bulk AS new_bulk
        ON new_bulk.week_start = calendar.week_start
    ORDER BY calendar.week_start
) TO 'outputs/site/weekly_segments.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 7. segment_shares.json：预热期后各类客户的销量占比（和 03 的检查 3 同一口径）
-- ---------------------------------------------------------------------
COPY (
    WITH segment_quantity AS (
        SELECT
            segment,
            SUM(quantity) AS quantity
        FROM customer_weeks
        WHERE NOT is_warmup
        GROUP BY segment

        UNION ALL

        SELECT
            'unknown',
            SUM(quantity)
        FROM clean_lines
        WHERE customer_id IS NULL
          AND invoice_date >= getvariable('warmup_end')
    )
    SELECT
        segment,
        quantity,
        round(100.0 * quantity / SUM(quantity) OVER (), 2) AS pct_quantity
    FROM segment_quantity
    ORDER BY quantity DESC
) TO 'outputs/site/segment_shares.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 8. threshold_sensitivity.json：高频阈值换成 3 / 6 / 13 次时的结果（和 03 的检查 5 同一口径）
-- ---------------------------------------------------------------------
COPY (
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
            AS n_customers_ever_high_frequency,
        threshold = 6 AS is_main_threshold
    FROM customer_weeks,
         (VALUES (3), (6), (13)) AS thresholds(threshold)
    WHERE NOT is_warmup
    GROUP BY threshold
    ORDER BY threshold
) TO 'outputs/site/threshold_sensitivity.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 8b. threshold_choice.json：阈值是怎么定的（和 03 的"阈值选择 1、2"同一口径，只用预热期数据）
-- ---------------------------------------------------------------------
-- 预热期内有购买的每个客户，在这 26 周里一共下了几单；三个候选阈值各覆盖多少客户、多少销量
COPY (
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
        thresholds.threshold,
        COUNT(*)                                                                    AS n_warmup_customers,
        COUNT(*) FILTER (WHERE n_invoices_26w >= thresholds.threshold)              AS n_customers_at_or_above,
        round(100.0 * COUNT(*) FILTER (WHERE n_invoices_26w >= thresholds.threshold)
              / COUNT(*), 1)                                                        AS pct_customers,
        round(100.0 * SUM(quantity_26w) FILTER (WHERE n_invoices_26w >= thresholds.threshold)
              / SUM(quantity_26w), 1)                                               AS pct_quantity,
        -- quantile_disc：取分布里真实存在的值（离散分位数），MySQL 没有内置分位数函数
        quantile_disc(n_invoices_26w, 0.90)                                         AS p90_invoices
    FROM warmup_customers,
         (VALUES (3), (6), (13)) AS thresholds(threshold)
    GROUP BY thresholds.threshold
    ORDER BY thresholds.threshold
) TO 'outputs/site/threshold_choice.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 9. bulk_by_segment.json：预热期后，清仓式大单在各类客户销量里的占比
-- ---------------------------------------------------------------------
-- 每一行销售明细按"下单客户在那一周属于哪一类"归类；没有客户 ID 的归为 unknown。
-- 用途：网页"目前的局限"一节。大单本身会让需求剧烈波动，
-- 如果它集中在某一类客户身上，后面检验"构成和波动的关系"时要分开报告。
COPY (
    WITH lines AS (
        SELECT
            lines.quantity,
            lines.is_bulk_outlier,
            COALESCE(weeks.segment, 'unknown') AS segment
        FROM clean_lines AS lines
        LEFT JOIN customer_weeks AS weeks
            ON  weeks.customer_id = lines.customer_id
            AND weeks.week_start = CAST(date_trunc('week', lines.invoice_date) AS DATE)
        WHERE lines.invoice_date >= getvariable('warmup_end')
    )
    SELECT
        segment,
        SUM(quantity)                                    AS units,
        SUM(quantity) FILTER (WHERE is_bulk_outlier)     AS bulk_units,
        round(100.0 * COALESCE(SUM(quantity) FILTER (WHERE is_bulk_outlier), 0) / SUM(quantity), 2)
            AS pct_bulk
    FROM lines
    GROUP BY segment
    ORDER BY pct_bulk DESC
) TO 'outputs/site/bulk_by_segment.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 10. retention_curve.json：加权平均留存曲线（和 04 的查询 2 同一口径）
-- ---------------------------------------------------------------------
COPY (
    SELECT
        months_since_first,
        COUNT(*)                                                      AS n_cohorts,
        SUM(cohort_size)                                              AS n_customers,
        round(100.0 * SUM(n_active_customers) / SUM(cohort_size), 2)  AS weighted_retention_pct
    FROM read_json_auto('outputs/cohort_retention.json')
    WHERE NOT is_left_censored_cohort
      AND NOT is_partial_month
      AND months_since_first BETWEEN 1 AND 12
    GROUP BY months_since_first
    HAVING COUNT(*) >= 3
    ORDER BY months_since_first
) TO 'outputs/site/retention_curve.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 11. basket_summary.json 和 basket_top_pairs.json：购物篮（和 05 同一口径）
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE invoice_items AS
SELECT DISTINCT
    invoice,
    stock_code
FROM clean_lines;

COPY (
    WITH items_per_invoice AS (
        SELECT
            invoice,
            COUNT(*) AS n_items
        FROM invoice_items
        GROUP BY invoice
    ),
    product_invoices AS (
        SELECT
            stock_code,
            COUNT(*) AS n_invoices
        FROM invoice_items
        GROUP BY stock_code
    )
    SELECT
        (SELECT COUNT(*) FROM items_per_invoice)                         AS n_invoices,
        (SELECT round(AVG(n_items), 1) FROM items_per_invoice)           AS avg_items_per_invoice,
        (SELECT quantile_cont(n_items, 0.5) FROM items_per_invoice)      AS median_items_per_invoice,
        (SELECT COUNT(*) FROM product_invoices
         WHERE n_invoices >= 0.01 * (SELECT COUNT(*) FROM items_per_invoice))
                                                                         AS n_frequent_products,
        (SELECT COUNT(*) FROM read_json_auto('outputs/basket_rules.json')) // 2
                                                                         AS n_pairs,
        (SELECT COUNT(*) FROM read_json_auto('outputs/basket_rules.json'))
                                                                         AS n_rules
) TO 'outputs/site/basket_summary.json' (FORMAT json, ARRAY true);

-- 两个方向的规则（A → B、B → A）lift 相同、置信度不同，合并成一对商品一行
COPY (
    WITH rules AS (
        SELECT *
        FROM read_json_auto('outputs/basket_rules.json')
    )
    SELECT
        forward.antecedent                  AS code_a,
        forward.antecedent_name             AS name_a,
        forward.consequent                  AS code_b,
        forward.consequent_name             AS name_b,
        forward.n_together,
        forward.support,
        forward.lift,
        forward.confidence                  AS confidence_a_to_b,
        backward.confidence                 AS confidence_b_to_a
    FROM rules AS forward
    JOIN rules AS backward
        ON  backward.antecedent = forward.consequent
        AND backward.consequent = forward.antecedent
    WHERE forward.antecedent < forward.consequent
    ORDER BY forward.lift DESC, forward.n_together DESC, code_a, code_b
    LIMIT 12
) TO 'outputs/site/basket_top_pairs.json' (FORMAT json, ARRAY true);


-- ---------------------------------------------------------------------
-- 12. explorer_products.json：商品需求曲线浏览器用的商品和周销量
-- ---------------------------------------------------------------------
-- 选哪些商品：
--   (a) 主样本里预热期后销量最大的 20 个商品（主样本定义和 06 相同：预热期后至少 26 周有销量）
--   (b) 主样本里被标记的清仓式大单件数最多的 3 个商品（看大单长什么样）
--   (c) 23077：学习日志 06 里用来说明"为什么只在在售区间补零"的例子
-- 每个商品的周序列来自 06 的 product_week_panel：只覆盖首次到末次销售周，
-- 区间内没卖出记 0，停业周记 NULL，首末两周不在里面。
COPY (
    WITH post_warmup AS (
        SELECT
            stock_code,
            COUNT(*) FILTER (WHERE quantity_total > 0)  AS n_weeks_with_sales,
            SUM(quantity_total)                         AS post_warmup_units,
            SUM(quantity_bulk)                          AS post_warmup_bulk_units
        FROM product_week_panel
        WHERE NOT is_warmup
        GROUP BY stock_code
    ),
    main_sample AS (
        SELECT *
        FROM post_warmup
        WHERE n_weeks_with_sales >= 26
    ),
    chosen AS (
        (SELECT stock_code, 'top_volume' AS reason
         FROM main_sample
         ORDER BY post_warmup_units DESC, stock_code
         LIMIT 20)

        UNION ALL

        (SELECT stock_code, 'bulk_orders' AS reason
         FROM main_sample
         WHERE post_warmup_bulk_units > 0
         ORDER BY post_warmup_bulk_units DESC, stock_code
         LIMIT 3)

        UNION ALL

        SELECT '23077', 'zero_fill_example'
    ),
    chosen_unique AS (
        SELECT
            stock_code,
            -- 同一个商品可能因为多个原因入选，保留第一个原因
            arg_min(reason, CASE reason WHEN 'top_volume' THEN 1
                                        WHEN 'bulk_orders' THEN 2
                                        ELSE 3 END) AS reason
        FROM chosen
        GROUP BY stock_code
    ),
    product_names AS (
        -- mode()：出现次数最多的值（DuckDB 特有聚合函数，MySQL 没有）
        SELECT
            stock_code,
            mode(description) AS description
        FROM clean_lines
        GROUP BY stock_code
    ),
    series AS (
        SELECT
            stock_code,
            MIN(week_start) FILTER (WHERE quantity_total > 0)  AS first_sale_week,
            MAX(week_start) FILTER (WHERE quantity_total > 0)  AS last_sale_week,
            SUM(quantity_total)                                AS total_units,
            SUM(quantity_bulk)                                 AS total_bulk_units,
            list({'week_start': week_start,
                  'units': quantity_total,
                  'bulk_units': quantity_bulk}
                 ORDER BY week_start)                          AS weeks
        FROM product_week_panel
        GROUP BY stock_code
    )
    SELECT
        chosen_unique.stock_code,
        product_names.description,
        chosen_unique.reason,
        COALESCE(post_warmup.n_weeks_with_sales, 0)  AS n_weeks_with_sales_post_warmup,
        COALESCE(post_warmup.n_weeks_with_sales, 0) >= 26  AS in_main_sample,
        COALESCE(post_warmup.post_warmup_units, 0)   AS post_warmup_units,
        series.first_sale_week,
        series.last_sale_week,
        series.total_units,
        series.total_bulk_units,
        series.weeks
    FROM chosen_unique
    JOIN product_names USING (stock_code)
    JOIN series        USING (stock_code)
    LEFT JOIN post_warmup USING (stock_code)
    ORDER BY post_warmup_units DESC, stock_code
) TO 'outputs/site/explorer_products.json' (FORMAT json, ARRAY true);


-- =====================================================================
-- 检查：重新算出 CLAUDE.md 第 8 节记录的关键数字，确认导出口径没有偏
-- =====================================================================

-- 检查 1：清洗后 1,001,871 行、4,702 个商品、5,851 个客户、39,390 张发票
SELECT clean_rows, n_products, n_customers, n_invoices, pct_rows_kept
FROM read_json_auto('outputs/site/facts.json');

-- 检查 2：预热期后销量占比，应为 复购 44.62 / 高频 37.96 / 新客 10.58 / 无 ID 6.84
SELECT segment, pct_quantity
FROM read_json_auto('outputs/site/segment_shares.json');

-- 检查 3：阈值 3 / 6 / 13 时高频占比，应为 59.66 / 40.74 / 23.59
SELECT threshold, pct_qty_high_frequency
FROM read_json_auto('outputs/site/threshold_sensitivity.json');

-- 检查 4：留存第 1、10、11、12 个月，应为 20.89 / 13.40 / 13.98 / 18.42
-- 注意最低点是第 10 个月（13.40%），不是第 11 个月；网页上的结论句按数据自动找最低点
SELECT months_since_first, weighted_retention_pct
FROM read_json_auto('outputs/site/retention_curve.json')
WHERE months_since_first IN (1, 10, 11, 12);

-- 检查 5：购物篮 708 个常见商品、542 对、1,084 条规则，平均每单 25.1 个不同商品
SELECT *
FROM read_json_auto('outputs/site/basket_summary.json');

-- 检查 6：周序列补全后每周正好一行（106 周），停业周四列都是 NULL
SELECT
    COUNT(*)                                                         AS n_weeks,
    COUNT(*) FILTER (WHERE is_store_closed)                          AS n_closed_weeks,
    COUNT(*) FILTER (WHERE is_store_closed AND high_frequency IS NOT NULL)  AS closed_weeks_with_values
FROM read_json_auto('outputs/site/weekly_segments.json');

-- 检查 7：周序列里各类客户的总销量 = 03 输出的总销量（补全没有多算或漏算）
SELECT
    (SELECT SUM(COALESCE(high_frequency, 0) + COALESCE(repeat, 0)
                + COALESCE(new, 0) + COALESCE(unknown, 0))
     FROM read_json_auto('outputs/site/weekly_segments.json'))       AS units_after_filling,
    (SELECT SUM(quantity)
     FROM read_json_auto('outputs/segment_weekly_summary.json'))     AS units_in_03_output;

-- 检查 7b：预热期后新客的清仓式大单件数，两种算法应一致（周序列加总 = bulk_by_segment 里新客那一行）
SELECT
    (SELECT SUM(new_bulk_units)
     FROM read_json_auto('outputs/site/weekly_segments.json')
     WHERE NOT is_warmup)                                            AS new_bulk_units_weekly,
    (SELECT bulk_units
     FROM read_json_auto('outputs/site/bulk_by_segment.json')
     WHERE segment = 'new')                                          AS new_bulk_units_by_segment;

-- 检查 8：清仓式大单主定义应为 327 行、423,159 件、占销量 3.86%
SELECT *
FROM read_json_auto('outputs/site/bulk_flags.json');

-- 检查 9：浏览器里的商品数，以及主样本商品数是否仍是 2,363（和 06 的 sample_selection 一致）
SELECT
    (SELECT COUNT(*) FROM read_json_auto('outputs/site/explorer_products.json'))  AS n_explorer_products,
    (SELECT COUNT(*)
     FROM (SELECT stock_code
           FROM product_week_panel
           WHERE NOT is_warmup
           GROUP BY stock_code
           HAVING COUNT(*) FILTER (WHERE quantity_total > 0) >= 26))           AS n_main_sample;
