// 网站用到的全部数据。
// 每个文件都由 sql/ 下的查询生成（outputs/site/ 下的由 sql/90_site_export.sql 生成），
// 网页里不写死任何分析数字。重新跑 SQL、再重新打包，网站内容就会跟着更新。

import factsRows from '../../outputs/site/facts.json'
import cleaningLog from '../../outputs/cleaning_log.json'
import cancelledOrders from '../../outputs/site/cancelled_orders.json'
import bulkExamples from '../../outputs/site/bulk_examples.json'
import bulkFlags from '../../outputs/site/bulk_flags.json'
import weekCalendar from '../../outputs/site/week_calendar.json'
import weeklySegments from '../../outputs/site/weekly_segments.json'
import segmentShares from '../../outputs/site/segment_shares.json'
import thresholdSensitivity from '../../outputs/site/threshold_sensitivity.json'
import thresholdChoice from '../../outputs/site/threshold_choice.json'
import bulkBySegment from '../../outputs/site/bulk_by_segment.json'
import cohortRetention from '../../outputs/cohort_retention.json'
import retentionCurve from '../../outputs/site/retention_curve.json'
import basketSummaryRows from '../../outputs/site/basket_summary.json'
import basketTopPairs from '../../outputs/site/basket_top_pairs.json'
import sampleSelection from '../../outputs/sample_selection.json'
import explorerProducts from '../../outputs/site/explorer_products.json'

// SQL 原文：?raw 让 Vite 把文件内容当成一段文字导入，
// 网页上"查看 SQL"显示的就是仓库里的文件本身
import sqlClean from '../../sql/02_clean.sql?raw'
import sqlCustomers from '../../sql/03_customers.sql?raw'
import sqlRetention from '../../sql/04_cohort_retention.sql?raw'
import sqlBasket from '../../sql/05_basket.sql?raw'
import sqlCalendar from '../../sql/06_week_calendar.sql?raw'
import sqlSiteExport from '../../sql/90_site_export.sql?raw'

import { toTimestamp } from './format.js'

const DAY_IN_MS = 24 * 60 * 60 * 1000

export const facts = factsRows[0]
export const basketSummary = basketSummaryRows[0]

export {
  cleaningLog,
  cancelledOrders,
  bulkExamples,
  weekCalendar,
  weeklySegments,
  thresholdSensitivity,
  cohortRetention,
  retentionCurve,
  basketTopPairs,
  sampleSelection,
  explorerProducts,
}

export const sqlFiles = {
  clean: { fileName: 'sql/02_clean.sql', source: sqlClean },
  customers: { fileName: 'sql/03_customers.sql', source: sqlCustomers },
  retention: { fileName: 'sql/04_cohort_retention.sql', source: sqlRetention },
  basket: { fileName: 'sql/05_basket.sql', source: sqlBasket },
  calendar: { fileName: 'sql/06_week_calendar.sql', source: sqlCalendar },
  siteExport: { fileName: 'sql/90_site_export.sql', source: sqlSiteExport },
}

// =====================================================================
// 由上面的数据直接推出来的量：只做查找、计数和加总，不做新的分析
// =====================================================================

// 数一数每一类各有几个：countBy(['a', 'b', 'a'], x => x) → { a: 2, b: 1 }
function countBy(items, getKey) {
  const counts = {}
  for (const item of items) {
    const key = getKey(item)
    counts[key] = (counts[key] ?? 0) + 1
  }
  return counts
}

// ---------- 清洗 ----------

// 按步骤编号查清洗日志：cleaningStep[4].rows_removed
export const cleaningStep = Object.fromEntries(cleaningLog.map((row) => [row.step_no, row]))
export const rawCleaningStep = cleaningLog[0]
export const finalCleaningStep = cleaningLog[cleaningLog.length - 1]

// 两个 sheet 重叠了几天（首尾两天都算）
export const overlapDays =
  (toTimestamp(facts.overlap_end) - toTimestamp(facts.overlap_start)) / DAY_IN_MS + 1

// 数据最后一个月有几天：最后一天是 12 月 9 日，就是 9 天
export const lastMonthDays = Number(facts.last_date.slice(8, 10))

// 按名称查三个大单标记：bulkFlag.is_bulk_outlier.n_rows
export const bulkFlag = Object.fromEntries(bulkFlags.map((row) => [row.flag, row]))

// ---------- 客户分群 ----------

// 预热期后的销量占比：{ repeat: 44.62, high_frequency: 37.96, ... }
export const shareBySegment = Object.fromEntries(
  segmentShares.map((row) => [row.segment, row.pct_quantity]),
)

// 主阈值那一行（is_main_threshold = true）
export const mainThreshold = thresholdSensitivity.find((row) => row.is_main_threshold)

// 主阈值是怎么定的（只用预热期数据）
export const thresholdChoiceMain = thresholdChoice.find(
  (row) => row.threshold === mainThreshold.threshold,
)

// 清仓式大单在各类客户销量里的占比：{ new: 9.04, repeat: 2.28, ... }
export const bulkShareBySegment = Object.fromEntries(
  bulkBySegment.map((row) => [row.segment, row.pct_bulk]),
)

const SEGMENT_KEYS = ['high_frequency', 'repeat', 'new', 'unknown']

function weekTotal(week) {
  return SEGMENT_KEYS.reduce((sum, key) => sum + week[key], 0)
}

// 预热期后、正常营业、不是首末周的那些周里，新客销量占比最高的一周
export const peakNewShareWeek = weeklySegments
  .filter((week) => !week.is_warmup && !week.is_store_closed && !week.is_edge_week)
  .map((week) => ({
    ...week,
    total: weekTotal(week),
    newShare: (100 * week.new) / weekTotal(week),
  }))
  .reduce((peak, week) => (week.newShare > peak.newShare ? week : peak))

// ---------- 周历 ----------

// 每一周归到一类（图上一类一个颜色）。顺序很重要：首末周、停业周优先判断。
export function weekCategory(week) {
  if (week.is_edge_week) {
    return 'edge'
  }
  if (week.is_store_closed) {
    return 'closed'
  }
  if (week.is_warmup) {
    return 'warmup'
  }
  return 'usable'
}

export const weekCategoryCounts = countBy(weekCalendar, weekCategory)
export const partialWeekCount = weekCalendar.filter((week) => week.is_partial_week).length
export const warmupWeekCount = weekCalendar.filter((week) => week.is_warmup).length
export const warmupEdgeWeekCount = weekCalendar.filter(
  (week) => week.is_warmup && week.is_edge_week,
).length
export const warmupClosedWeekCount = weekCalendar.filter(
  (week) => week.is_warmup && week.is_store_closed,
).length
export const closedWeeks = weekCalendar.filter((week) => week.is_store_closed)

// 正常一周营业几天：停业周以外，最常见的营业天数
const tradingDayCounts = countBy(
  weekCalendar.filter((week) => !week.is_store_closed),
  (week) => week.n_trading_days,
)
export const normalTradingDays = Number(
  Object.entries(tradingDayCounts).sort((a, b) => b[1] - a[1])[0][0],
)

// ---------- 样本 ----------

export const mainSample = sampleSelection.find((row) => row.sample_name === 'main')
export const robustSample = sampleSelection.find((row) => row.sample_name === 'robust')

// ---------- 留存 ----------

// 按月份查加权留存率：retentionByMonth[1] → 20.89
export const retentionByMonth = Object.fromEntries(
  retentionCurve.map((row) => [row.months_since_first, row.weighted_retention_pct]),
)

// 左截断的同期群（2009-12）第 1 个月的留存率，口径同 04 的查询 3（按人数加权）
const leftCensoredMonthOneRows = cohortRetention.filter(
  (row) => row.is_left_censored_cohort && row.months_since_first === 1 && !row.is_partial_month,
)
const leftCensoredCustomers = leftCensoredMonthOneRows.reduce(
  (sum, row) => sum + row.cohort_size,
  0,
)
const leftCensoredActive = leftCensoredMonthOneRows.reduce(
  (sum, row) => sum + row.n_active_customers,
  0,
)
export const leftCensoredMonthOne = (100 * leftCensoredActive) / leftCensoredCustomers

// ---------- 商品浏览器 ----------

// 每种入选原因各有几个商品：{ top_volume: 20, bulk_orders: 3, zero_fill_example: 1 }
export const explorerReasonCounts = countBy(explorerProducts, (product) => product.reason)
