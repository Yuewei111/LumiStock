-- =====================================================================
-- 00_load_raw.sql
-- 读入 UCI Online Retail II 原始 Excel（两个 sheet），统一列名和类型，
-- 存成 parquet，供后续所有 SQL 使用。
--
-- 这一步【不删除任何行】，只做格式转换。清洗规则在 01_clean.sql 里单独实现，
-- 这样每条规则删掉多少行都能单独统计。
--
-- 运行：python analysis/run_sql.py sql/00_load_raw.sql
-- =====================================================================

-- DuckDB 读 Excel 需要 excel 扩展（MySQL 没有直接读文件的功能，
-- 一般要先用 LOAD DATA INFILE 导入 CSV）。INSTALL 只在第一次运行时下载。
INSTALL excel;
LOAD excel;

-- 为什么用 all_varchar = true：
-- DuckDB 会根据前几行自动推断类型，Invoice 和 StockCode 开头都是纯数字，
-- 会被推断成 DOUBLE，但后面有 'C489449'（取消单）、'79323P' 这种带字母的值。
-- 所以先全部按文本读，再在下面手动转换类型。
CREATE OR REPLACE TABLE raw_text AS
SELECT 'Year 2009-2010' AS source_sheet, *
FROM read_xlsx('data/raw/online_retail_II.xlsx',
               sheet = 'Year 2009-2010',
               all_varchar = true)
UNION ALL
SELECT 'Year 2010-2011' AS source_sheet, *
FROM read_xlsx('data/raw/online_retail_II.xlsx',
               sheet = 'Year 2010-2011',
               all_varchar = true);

-- 转换类型，列名改成 snake_case（原列名 "Customer ID" 带空格，写 SQL 时要加双引号，不方便）
CREATE OR REPLACE TABLE raw_transactions AS
SELECT
    source_sheet,
    Invoice                                   AS invoice,
    StockCode                                 AS stock_code,
    Description                               AS description,
    CAST(Quantity AS INTEGER)                 AS quantity,
    -- Excel 把日期存成"从 1899-12-30 起算的天数"（如 40148.3229 = 2009-12-01 07:45）。
    -- 天数 × 86400 = 秒数，取整后加到起点上。
    -- to_seconds() 是 DuckDB 函数，返回 INTERVAL；MySQL 里对应 DATE_ADD(..., INTERVAL n SECOND)。
    TIMESTAMP '1899-12-30 00:00:00'
        + to_seconds(CAST(round(CAST(InvoiceDate AS DOUBLE) * 86400) AS BIGINT))
                                              AS invoice_date,
    -- 原始价格有浮点误差（如 2.5499999999999998），四舍五入到 3 位小数。
    -- 用 3 位而不是 2 位，是因为数据里有 0.001 的价格（只出现在 PADS、BANK CHARGES 这类非商品行）。
    round(CAST(Price AS DOUBLE), 3)           AS price,
    CAST("Customer ID" AS INTEGER)            AS customer_id,
    Country                                   AS country
FROM raw_text;

-- 存成 parquet：列式存储的压缩文件，读取比 Excel 快得多（Excel 每次要解析约 4 秒）。
-- COPY ... TO 是 DuckDB 的导出语法，类似 MySQL 的 SELECT ... INTO OUTFILE。
COPY raw_transactions TO 'data/processed/raw_transactions.parquet' (FORMAT parquet);

-- 检查：行数应为 1,067,371（525,461 + 541,910）
SELECT source_sheet, COUNT(*) AS n_rows
FROM raw_transactions
GROUP BY source_sheet
ORDER BY source_sheet;

-- 检查：类型和前几行
DESCRIBE raw_transactions;

SELECT *
FROM raw_transactions
LIMIT 5;
