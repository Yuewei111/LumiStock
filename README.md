# LumiStock

电商商品客户构成与销量波动研究

同样一周卖出 100 件，有的商品主要卖给第一次来的新客户，有的主要卖给每个月固定补货的老客户。LumiStock 想回答的问题是：一个商品「是谁在买」，能不能帮商家更准确地判断它接下来的销量波动，为备货提供参考。

> 这是一篇课程研究论文的配套项目。数据是观察数据，结论只说明相关关系，不代表因果。

## 研究问题与方法

- **数据**：UCI Online Retail II，英国一家线上礼品零售商 2009-12 至 2011-12 的约 107 万行交易记录。这家店的客户里批发商比较多，解读结果时要考虑这一点。
- **客户构成**：按周把客户分成新客户、回头客和高频客户，再算出每个商品的件数分别由哪类客户买走。
- **第一步**：用横截面回归，分析商品的客户构成和下一阶段销量波动之间的关系。
- **第二步**：以「只用历史销量」为基线，比较加入客户构成后，样本外的销量预测误差是否估得更准，用覆盖率和 pinball loss 评估。

## 主要发现

加入客户构成后，样本外预测误差的估计比只用历史销量更准确。

回归和预测评估部分的代码正在整理，之后会补充到本仓库。

## 数据处理流程

每一步都是一个独立的 DuckDB SQL 文件：读入上一步的结果，输出新的文件，可以单独运行和检查。

| 步骤 | 文件 | 做什么 |
|---|---|---|
| 00 | `sql/00_load_raw.sql` | 读入原始 Excel 数据 |
| 01 | `sql/01_explore.sql` | 探索数据，为清洗规则找依据（只读） |
| 02 | `sql/02_clean.sql` | 清洗数据：去重，去掉取消的订单、异常数量和价格、运费等非商品记录 |
| 03 | `sql/03_customers.sql` | 按周给客户分层：新客户 / 回头客 / 高频客户 |
| 04 | `sql/04_cohort_retention.sql` | 按首次购买月份计算客户留存 |
| 05 | `sql/05_basket.sql` | 商品关联分析：哪些商品常被一起购买 |
| 06 | `sql/06_week_calendar.sql` | 生成交易周历和「商品 × 周」的面板数据 |
| 90 | `sql/90_site_export.sql` | 把结果整理成网站使用的 JSON 文件 |

## 几个关键处理

- **不用未来的数据**：给客户分层时，只用这一周之前的购买记录，避免分析时偷看到「未来的信息」。
- **客户构成按件数算**：一个商品的客户构成，看的是各类客户买走的件数占比，而不是人数占比。
- **节假日单独处理**：圣诞节关店的两周算作缺失，而不是销量为零。

## 展示网站

`src/` 里是用 React + Vite 做的静态网站（中文），网站上的数字都直接读取 `outputs/` 里的结果文件。网站由我提出需求，借助 Codex 和 Claude Code 开发，并根据效果反复修改迭代。

## 运行方式

需要 Python 3.12。第一次运行步骤 00 时需要联网，用来安装 DuckDB 的 Excel 扩展。

```
python -m venv .venv
.venv/Scripts/python -m pip install -r requirements.txt   # macOS/Linux：.venv/bin/python
```

把 `online_retail_II.xlsx` 下载到 `data/raw/`，然后在项目根目录按顺序运行：

```
python analysis/run_sql.py sql/00_load_raw.sql
python analysis/run_sql.py sql/02_clean.sql
python analysis/run_sql.py sql/01_explore.sql      # 可选
python analysis/run_sql.py sql/03_customers.sql
python analysis/run_sql.py sql/04_cohort_retention.sql
python analysis/run_sql.py sql/05_basket.sql
python analysis/run_sql.py sql/06_week_calendar.sql
python analysis/run_sql.py sql/90_site_export.sql
```

查看网站（需要 Node.js 和 pnpm）：

```
pnpm install
pnpm build
pnpm preview
```

## 目录结构

```
sql/         按顺序编号的 DuckDB 查询（数据处理流程）
analysis/    Python 运行脚本
docs/        数据探索记录和方法说明
outputs/     网站使用的结果文件
data/        原始和处理后的数据（不上传，见 data/README.md）
src/         展示网站（React + Vite + Recharts）
```

## 技术栈

DuckDB SQL、Python（pandas）、React + Vite + Recharts
