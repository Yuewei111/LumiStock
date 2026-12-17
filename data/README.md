# LumiStock data

原始数据和中间结果都不提交到 Git（见 `.gitignore`），按下面的步骤可以全部重新生成。

## raw/

`online_retail_II.xlsx`：UCI Online Retail II 数据集，从
https://archive.ics.uci.edu/dataset/502/online+retail+ii 下载后放在这里。

## processed/

全部由 `sql/` 下的查询生成，不要手动修改。

| 文件 | 生成它的 SQL | 内容 |
|---|---|---|
| `raw_transactions.parquet` | `00_load_raw.sql` | 两个 sheet 合并、转换类型后的原始数据，1,067,371 行，没有删除任何行 |
| `clean_transactions.parquet` | `02_clean.sql` | 清洗后的交易明细，1,001,871 行。含 `line_id`（唯一行号）、`duplicate_copies`（去重前这一行有几份）和大单标记列 |
| `cancellations.parquet` | `02_clean.sql` | 每一行取消单（Invoice 以 C 开头）及其配对状态：`matched_24h` / `matched_later` / `unmatched`，共 19,104 行 |
| `customer_week_segments.parquet` | `03_customers.sql` | 客户 × 周的分群（new / repeat / high_frequency），每周只用之前 26 周的历史；`is_warmup` 标记预热期（2010-05-31 之前） |
| `week_calendar.parquet` | `06_week_calendar.sql` | 每周一行，共 106 周：营业天数、是否停业周、是否首末周、是否不完整周、是否预热期 |
| `product_week_panel.parquet` | `06_week_calendar.sql` | 商品 × 周的骨架，只覆盖每个商品首次销售周到末次销售周：无销售的周记 0，停业周记 NULL，不含首末两周 |

`outputs/` 下的 JSON 是给网站和论文用的汇总结果，各自由同编号的 SQL 生成。

## 运行方式（在项目根目录）

```
.venv\Scripts\python.exe analysis\run_sql.py sql\00_load_raw.sql
.venv\Scripts\python.exe analysis\run_sql.py sql\02_clean.sql
.venv\Scripts\python.exe analysis\run_sql.py sql\03_customers.sql
.venv\Scripts\python.exe analysis\run_sql.py sql\04_cohort_retention.sql
.venv\Scripts\python.exe analysis\run_sql.py sql\05_basket.sql
.venv\Scripts\python.exe analysis\run_sql.py sql\06_week_calendar.sql
```

`01_explore.sql` 只做探索，不生成文件；它的第 11 节读的是清洗后的数据，所以要在 02 之后运行。
