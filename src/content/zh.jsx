// =====================================================================
// 网页上的全部中文文字
// =====================================================================
// 数字一律从 lib/data.js 读取（data.js 读的是 SQL 导出的 JSON），这里不手写任何分析结果。
// 结论性的句子（例如"删得最多的是哪一步""第 12 个月回升"）是按当前导出结果写的：
// 重新运行 SQL 后，如果数字之间的大小关系变了，这里的措辞也要跟着改。
// 以后做英文版时，复制一份为 en.jsx，保持同样的结构，只翻译文字。

import {
  basketSummary,
  basketTopPairs,
  bulkExamples,
  bulkFlag,
  bulkShareBySegment,
  cancelledOrders,
  cleaningLog,
  cleaningStep,
  closedWeeks,
  explorerReasonCounts,
  facts,
  finalCleaningStep,
  lastMonthDays,
  leftCensoredMonthOne,
  mainSample,
  mainThreshold,
  normalTradingDays,
  overlapDays,
  partialWeekCount,
  peakNewShareWeek,
  rawCleaningStep,
  retentionByMonth,
  retentionCurve,
  robustSample,
  shareBySegment,
  thresholdChoiceMain,
  thresholdSensitivity,
  warmupClosedWeekCount,
  warmupEdgeWeekCount,
  warmupWeekCount,
  weekCategoryCounts,
} from '../lib/data.js'
import {
  formatDateLong,
  formatDateTime,
  formatDecimal,
  formatDuration,
  formatInteger,
  formatMonthLabel,
  formatPercent,
  formatPounds,
  formatPoundsRounded,
} from '../lib/format.js'

const UCI_URL = 'https://archive.ics.uci.edu/dataset/502/online+retail+ii'
// 引用格式和 DOI 按 UCI 数据集页面上给出的写法
const DATASET_DOI_URL = 'https://doi.org/10.24432/C5CG6D'

// ---------------------------------------------------------------------
// 客户类别的名称
// ---------------------------------------------------------------------
const segmentNames = {
  high_frequency: '高频客户',
  repeat: '复购客户',
  new: '新客',
  unknown: '没有客户编号的销量',
}

const segmentShortNames = {
  high_frequency: '高频',
  repeat: '复购',
  new: '新客',
  unknown: '无编号',
}

// ---------------------------------------------------------------------
// 数据清洗用到的说法和推导
// ---------------------------------------------------------------------

// 图和表里每一步的完整说明
const stepLabels = {
  0: '原始数据',
  1: `去掉两个 sheet 重叠的 ${overlapDays} 天`,
  2: '统一商品编码的大小写和空格（不删行）',
  3: '删除完全重复的行',
  4: '删除 24 小时内被全额取消的原订单',
  5: '删除取消单（发票号以 C 开头）',
  6: '删除其他数量 ≤ 0 的行（库存调整）',
  7: '删除单价 ≤ 0 的行',
  8: '删除非商品编码（运费、手续费等）',
}

// 同样的步骤，放进句子里用的短说法
const stepNouns = {
  1: `两个 sheet 重叠的 ${overlapDays} 天`,
  3: '完全重复的行',
  4: '24 小时内被全额取消的原订单',
  5: '取消单',
  6: '库存调整',
  7: '单价 ≤ 0 的行',
  8: '运费、手续费这类非商品行',
}

// 某个口径下删得最多的几步（只比较正数）
function largestSteps(field, count) {
  return cleaningLog
    .filter((row) => row.step_no > 0 && row[field] > 0)
    .sort((a, b) => b[field] - a[field])
    .slice(0, count)
}

const [mostRowsStep, secondRowsStep] = largestSteps('rows_removed', 2)
const [mostRevenueStep] = largestSteps('revenue_removed', 1)
const unitsGainedByCleaning = finalCleaningStep.quantity_after - rawCleaningStep.quantity_after
const cleaningStepCount = cleaningLog.length - 1

const biggestCancellation = cancelledOrders[0]
const biggestBulkLine = bulkExamples[0]
const bulkOutlier = bulkFlag.is_bulk_outlier

// ---------------------------------------------------------------------
// 客户分群用到的推导
// ---------------------------------------------------------------------

// 预热期后，复购和高频客户合计的销量占比
const coreSegmentsShare = shareBySegment.repeat + shareBySegment.high_frequency

// 预热期后销量占比最大的两类客户
const segmentsByShare = Object.entries(shareBySegment).sort((a, b) => b[1] - a[1])
const [largestSegment, largestShare] = segmentsByShare[0]
const [secondSegment, secondShare] = segmentsByShare[1]

const lowestThreshold = thresholdSensitivity[0]
const highestThreshold = thresholdSensitivity[thresholdSensitivity.length - 1]

// 中文和数字之间留一个空格："……28 日和 2010 年……"
const closedWeekDates = closedWeeks.map((week) => formatDateLong(week.week_start)).join('和 ')

// ---------------------------------------------------------------------
// 留存用到的推导
// ---------------------------------------------------------------------
const firstRetention = retentionCurve[0]
const lastRetention = retentionCurve[retentionCurve.length - 1]
const lowestRetention = retentionCurve.reduce((lowest, row) =>
  row.weighted_retention_pct < lowest.weighted_retention_pct ? row : lowest,
)

const strongestPair = basketTopPairs[0]

// 一段商品名，用无衬线字体显示（原始数据里商品名都是大写英文）
function ProductName({ children }) {
  return <span className="product-name">{children}</span>
}

// =====================================================================
export const zh = {
  common: {
    viewSql: '查看 SQL',
    viewTable: '查看数据表',
    methodNote: '方法说明',
    status: {
      done: '已完成',
      next: '下一步',
      planned: '计划中',
    },
    unitsSuffix: '件',
    total: '合计',
    storeClosed: '停业，记为缺失',
    weekTitle: (week) => `${formatDateLong(week.week_start)}这一周`,
  },

  segments: {
    names: segmentNames,
    shortNames: segmentShortNames,
  },

  masthead: {
    wordmark: 'LumiStock',
    descriptor: '电子商务本科毕业研究 · 第一阶段结果',
    navLabel: '页面目录',
    nav: [
      { id: 'question', label: '问题' },
      { id: 'cleaning', label: '数据清洗' },
      { id: 'customers', label: '谁在买' },
      { id: 'retention', label: '回头客' },
      { id: 'basket', label: '一起买' },
      { id: 'timeline', label: '时间轴与样本' },
      { id: 'next', label: '下一步' },
    ],
  },

  // -------------------------------------------------------------------
  opening: {
    title: '销量差不多的两件商品，买它们的人不一样，备货该不该一样？',
    standfirst: (
      <>
        LumiStock 是一项电子商务本科毕业研究。数据是英国一家网上礼品零售商从{' '}
        {formatDateLong(facts.first_date)}到 {formatDateLong(facts.last_date)}{' '}
        的全部交易记录，这家店的客户里有很多批发商。研究想回答三件事：一件商品的销量里，新客、复购客户、高频客户各占多少（下面叫"买家构成"）；买家构成不同的商品，需求的波动是不是也不同；把买家构成放进需求预测和库存策略，备货能不能更准。
      </>
    ),
    progress: (
      <>
        目前完成了第一阶段：数据清洗和客户分析。页面上的每个数字都来自仓库里 SQL
        的运行结果；还没做完的部分列在最后，不放任何示意数字。
      </>
    ),
    chainHeading: '研究链条',
    chain: [
      {
        name: '客户信息',
        detail: '清洗交易记录，按时间切片给客户分群',
        status: 'done',
      },
      {
        name: '商品的买家构成',
        detail: '每件商品每周，各类客户贡献的销量占比',
        status: 'next',
      },
      {
        name: '需求特征',
        detail: '需求的平均水平、波动和间歇程度',
        status: 'planned',
      },
      {
        name: '库存决策',
        detail: '只看总销量和加入买家构成，比较缺货率和库存成本',
        status: 'planned',
      },
    ],
    docketHeading: '数据清单',
    docket: [
      {
        label: '数据来源',
        value: <a href={UCI_URL}>UCI Online Retail II</a>,
      },
      {
        label: '时间范围',
        value: `${facts.first_date} 至 ${facts.last_date}`,
      },
      {
        label: '原始记录',
        value: `${formatInteger(facts.raw_rows)} 行`,
      },
      {
        label: '清洗后',
        value: `${formatInteger(facts.clean_rows)} 行（保留 ${formatPercent(facts.pct_rows_kept)}）`,
      },
      {
        label: '销量',
        value: `${formatInteger(facts.clean_units)} 件`,
      },
      {
        label: '销售额',
        value: formatPoundsRounded(facts.clean_revenue),
      },
      {
        label: '商品',
        value: `${formatInteger(facts.n_products)} 个`,
      },
      {
        label: '有编号的客户',
        value: `${formatInteger(facts.n_customers)} 位`,
      },
      {
        label: '发票',
        value: `${formatInteger(facts.n_invoices)} 张`,
      },
      {
        label: '国家和地区',
        value: `${formatInteger(facts.n_countries)} 个`,
      },
      {
        label: '没有客户编号',
        value: `占行数 ${formatPercent(facts.pct_rows_no_customer_id)}，占件数 ${formatPercent(facts.pct_units_no_customer_id)}`,
      },
    ],
  },

  // -------------------------------------------------------------------
  cleaning: {
    heading: '数据清洗：删掉了什么，为什么删',
    intro: (
      <>
        <p>
          原始数据有 {formatInteger(rawCleaningStep.rows_after)} 行。清洗一共{' '}
          {cleaningStepCount} 步，最后留下 {formatInteger(finalCleaningStep.rows_after)}{' '}
          行，是原始数据的 {formatPercent(facts.pct_rows_kept)}。每一步删了多少行、多少件、多少钱，都记在清洗日志{' '}
          <code>outputs/cleaning_log.json</code> 里，下面的图直接读这份日志。
        </p>
        <p>
          删除只针对"需求"这个口径。取消和退货不算需求，但它们本身也有信息，所以单独存了一张表，之后可以单独分析。
        </p>
      </>
    ),
    stepLabels,
    metricControlLabel: '按什么口径看',
    metricOptions: [
      { value: 'rows', label: '行数' },
      { value: 'units', label: '件数' },
      { value: 'revenue', label: '金额' },
    ],
    metricTitles: {
      rows: `按行数算，删得最多的是${stepNouns[mostRowsStep.step_no]}（${formatInteger(mostRowsStep.rows_removed)} 行）和${stepNouns[secondRowsStep.step_no]}（${formatInteger(secondRowsStep.rows_removed)} 行）`,
      units: `按件数算，删掉数量为负的行以后，总件数反而比原始数据多了 ${formatInteger(unitsGainedByCleaning)} 件`,
      revenue: `按金额算，删得最多的是${stepNouns[mostRevenueStep.step_no]}（${formatPoundsRounded(mostRevenueStep.revenue_removed)}）`,
    },
    metricSubtitles: {
      rows: '每一步删掉的行数',
      units: '每一步删掉的件数；负数表示删掉的是数量为负的行（取消、库存调整）',
      revenue: '每一步删掉的销售额（英镑）；负数表示删掉的是金额为负的行',
    },
    formatMetricValue(metric, value) {
      if (metric === 'revenue') {
        return formatPoundsRounded(value)
      }
      return formatInteger(value)
    },
    chartNotes: (
      <p>
        原始数据是 {formatInteger(rawCleaningStep.rows_after)} 行、
        {formatInteger(rawCleaningStep.quantity_after)} 件；清洗后是{' '}
        {formatInteger(finalCleaningStep.rows_after)} 行、
        {formatInteger(finalCleaningStep.quantity_after)} 件。第 2 步只统一格式，不删行。
      </p>
    ),
    stepTableColumns: {
      step: '步骤',
      action: '做了什么',
      rowsRemoved: '删掉的行',
      unitsRemoved: '删掉的件数',
      revenueRemoved: '删掉的金额',
      rowsAfter: '剩下的行',
    },

    overlapHeading: `同样的 ${overlapDays} 天，在两个 sheet 里各出现一次`,
    overlapBody: (
      <p>
        原始 Excel 文件有两个 sheet：Year 2009-2010 和 Year 2010-2011。
        {formatDateLong(facts.overlap_start)}到 {formatDateLong(facts.overlap_end)}{' '}
        这 {overlapDays} 天在两个 sheet 里都有，一共 {formatInteger(cleaningStep[1].rows_removed)}{' '}
        行完全一样。不删的话，这几天的销量会被算两遍，而 12 月初正好是旺季。
      </p>
    ),

    cancelHeading: `下单 ${formatDuration(biggestCancellation.minutes_until_cancelled)}后，${formatInteger(biggestCancellation.units)} 件全部取消`,
    cancelBody: (
      <>
        <p>
          {formatDateTime(biggestCancellation.order_time)}，一位客户下单{' '}
          {formatInteger(biggestCancellation.units)} 件{' '}
          <ProductName>{biggestCancellation.description}</ProductName>（单价{' '}
          {formatPounds(biggestCancellation.unit_price)}），
          {formatDuration(biggestCancellation.minutes_until_cancelled)}
          后整单取消。如果只删掉取消单、留下原订单，这件商品那一周的需求就会凭空多出{' '}
          {formatInteger(biggestCancellation.units)} 件。
        </p>
        <p>
          第 4 步的规则是：同一位客户、同一件商品、同样的数量，在 24
          小时内被全额取消的原订单，和取消单一对一配对，配上的原订单删掉，一共{' '}
          {formatInteger(cleaningStep[4].rows_removed)} 行；取消单本身在第 5
          步统一删除。超过 24 小时才取消的，更像退货，原订单保留。
        </p>
      </>
    ),
    cancelTableTitle: `24 小时内被全额取消的最大 ${cancelledOrders.length} 笔订单`,
    cancelTableSubtitle: '原订单已在第 4 步删除',
    cancelTableColumns: {
      code: '商品编码',
      product: '商品',
      units: '件数',
      price: '单价',
      orderTime: '下单时间',
      delay: '多久后取消',
    },
    formatDelay: formatDuration,

    bulkHeading: '清仓式大单：只标记，不删除',
    bulkBody: (
      <>
        <p>
          有些订单数量极大、单价极低，看起来像清仓处理。比如{' '}
          {formatDateLong(biggestBulkLine.order_date)}，一位客户以{' '}
          {formatPounds(biggestBulkLine.unit_price)} 的单价买了{' '}
          {formatInteger(biggestBulkLine.units)} 个{' '}
          <ProductName>{biggestBulkLine.description}</ProductName>
          。这件商品的中位单价是 {formatPounds(biggestBulkLine.median_price)}
          ，平时每周的销量中位数只有 {formatInteger(biggestBulkLine.median_weekly_units)} 件。
        </p>
        <p>
          这样的订单确实发生过，删掉不合适；但它不代表日常需求，留着又会干扰需求分析。所以只加标记，不删除：
        </p>
        <ul>
          <li>
            单价低于这件商品中位单价的 30%：{formatInteger(bulkFlag.is_low_price.n_rows)} 行
          </li>
          <li>
            数量超过这件商品周销量中位数的 20 倍：{formatInteger(bulkFlag.is_huge_qty.n_rows)} 行
          </li>
          <li>
            两条同时满足，记为清仓式大单：{formatInteger(bulkOutlier.n_rows)} 行、
            {formatInteger(bulkOutlier.units)} 件，占清洗后总件数的{' '}
            {formatPercent(bulkOutlier.pct_units)}，但只占销售额的{' '}
            {formatPercent(bulkOutlier.pct_revenue)}，涉及 {formatInteger(bulkOutlier.n_products)}{' '}
            个商品
          </li>
        </ul>
        <p>后面分析需求时，会分别报告包含和不包含这些订单的结果。</p>
      </>
    ),
    bulkTableTitle: `数量最大的 ${bulkExamples.length} 行清仓式大单`,
    bulkTableSubtitle: '中位单价、周销量中位数都按这件商品清洗后的全部记录计算；周销量中位数只算有销量的周',
    bulkTableColumns: {
      date: '日期',
      code: '商品编码',
      product: '商品',
      units: '件数',
      price: '单价',
      medianPrice: '中位单价',
      medianWeekly: '周销量中位数',
    },

    method: (
      <ul>
        <li>
          每条规则都先用探索查询（<code>sql/01_explore.sql</code>
          ）在数据里核实，再写进清洗脚本；每一步都记录删掉的行数、件数和金额。
        </li>
        <li>
          商品编码统一成大写、去掉首尾空格，例如 <code>85123a</code> 和 <code>85123A</code>{' '}
          是同一件商品。
        </li>
        <li>
          完全重复的行只保留一份。清洗后的表里记着每一行原来有几份，可以还原出"不删重复"的版本，做敏感性检查。
        </li>
        <li>
          取消单配对是一对一的：一张取消单最多抵消一行原订单，一行原订单也只能被抵消一次。
        </li>
        <li>没有客户编号的行保留在商品的总需求里，但不参与买家构成的计算。</li>
      </ul>
    ),
  },

  // -------------------------------------------------------------------
  customers: {
    heading: '谁在买：每周给客户重新分一次类',
    intro: (
      <>
        <p>
          同一位客户，今天是新客，几个月后可能就成了常客。所以分类不是一次定死，而是每周重新判断，而且只看这一周之前的购买记录，不看这一周和以后的。规则是：
        </p>
        <ul>
          <li>
            <strong>新客</strong>：这一周之前从没买过。
          </li>
          <li>
            <strong>高频客户</strong>：过去 26 周里下单不少于 {mainThreshold.threshold}{' '}
            次，相当于平均每月至少一单。
          </li>
          <li>
            <strong>复购客户</strong>：以前买过，但没达到高频的门槛。
          </li>
          <li>
            <strong>没有客户编号的销量</strong>单独算一类，不参与分类。
          </li>
        </ul>
        <p>
          数据从 2009 年 12
          月才开始。最早那几周，几乎所有客户看起来都是"新客"，其实很多是老客户，只是更早的记录不在数据里，这叫左截断。所以前{' '}
          {warmupWeekCount} 周作为预热期，只用来积累历史，不进入分析。
        </p>
      </>
    ),
    modeControlLabel: '纵轴口径',
    modeOptions: [
      { value: 'units', label: '件数' },
      { value: 'share', label: '占比' },
    ],
    weeklyTitle: `预热期之后，复购和高频客户合计贡献了 ${formatPercent(coreSegmentsShare)} 的销量`,
    weeklySubtitles: {
      units: '每周销量（件）。颜色变浅的一段是预热期；断开的地方是停业周。',
      share: '每周销量里各类客户的占比。颜色变浅的一段是预热期；断开的地方是停业周。',
    },
    warmupLabel: '预热期',
    weeklyNotes: (
      <>
        <p>
          {closedWeekDates}这两周停业，记为缺失，所以图上断开，而不是掉到 0。
        </p>
        <p>
          预热期后，新客占比最高的是 {formatDateLong(peakNewShareWeek.week_start)}
          这一周：新客贡献了 {formatPercent(peakNewShareWeek.newShare, 1)} 的销量，其中{' '}
          {formatInteger(peakNewShareWeek.new_bulk_units)}{' '}
          件是清仓式大单。新客占比偶尔冲高，不一定是来了很多新客户，也可能只是一两笔一次性的大批量采购。
        </p>
      </>
    ),

    shareTitle: `预热期后，${segmentNames[largestSegment]}贡献的销量最多（${formatPercent(largestShare)}），其次是${segmentNames[secondSegment]}（${formatPercent(secondShare)}）`,
    shareSubtitle: `${formatDateLong(facts.warmup_end)}到 ${formatDateLong(facts.last_date)}，各类客户的销量占总件数的比例`,
    shareBarLabel: (shares) =>
      Object.entries(shares)
        .map(([segment, share]) => `${segmentShortNames[segment]} ${formatPercent(share)}`)
        .join('，'),

    thresholdIntro: (
      <p>
        "高频"的门槛定在 {mainThreshold.threshold}{' '}
        次，只用了预热期的数据：预热期里有购买的 {formatInteger(thresholdChoiceMain.n_warmup_customers)}{' '}
        位客户，26 周内下单次数的 90% 分位数是 {thresholdChoiceMain.p90_invoices}{' '}
        次；下单不少于 {mainThreshold.threshold} 次的正好是前{' '}
        {formatPercent(thresholdChoiceMain.pct_customers, 1)} 的客户，他们贡献了这段时间{' '}
        {formatPercent(thresholdChoiceMain.pct_quantity, 1)}{' '}
        的销量。不用之后的数据来定门槛，是为了避免"先看到结果再定规则"。
      </p>
    ),
    thresholdTitle: `把高频门槛从 ${lowestThreshold.threshold} 次换成 ${highestThreshold.threshold} 次，高频客户的销量占比从 ${formatPercent(lowestThreshold.pct_qty_high_frequency)} 降到 ${formatPercent(highestThreshold.pct_qty_high_frequency)}`,
    thresholdSubtitle: '预热期后、有客户编号的销量；每根横条从左到右依次是高频、复购、新客',
    thresholdLabel: (threshold) => `≥ ${threshold} 次`,
    mainThresholdTag: '主口径',
    thresholdValue: (row) => `高频 ${formatPercent(row.pct_qty_high_frequency)}`,
    thresholdNotes: (
      <>
        <p>
          门槛只决定"复购"和"高频"怎么划分，新客的占比不变（
          {formatPercent(mainThreshold.pct_qty_new)}）。这里只算有客户编号的销量，所以和上图的新客占比（
          {formatPercent(shareBySegment.new)}）口径不同。
        </p>
        <p>
          结论会受门槛影响，所以后面每一步分析都会用 {lowestThreshold.threshold} 次和{' '}
          {highestThreshold.threshold} 次再做一遍，看结论是否还成立。
        </p>
      </>
    ),
    thresholdTableColumns: {
      threshold: '高频门槛',
      high: '高频',
      repeat: '复购',
      new: '新客',
      customers: '当过高频的客户',
    },

    caveatHeading: '要注意：新客的销量和清仓式大单搅在一起',
    caveatBody: (
      <p>
        预热期后，新客买的东西里有 {formatPercent(bulkShareBySegment.new)}{' '}
        是清仓式大单；复购客户是 {formatPercent(bulkShareBySegment.repeat)}，高频客户只有{' '}
        {formatPercent(bulkShareBySegment.high_frequency)}
        。所以"新客占比高"的商品或周，有一部分其实是一次性的清仓采购。之后比较不同买家构成商品的需求波动时，会把这类订单分开处理。
      </p>
    ),

    method: (
      <ul>
        <li>
          "过去 26 周"用窗口函数按日期往回数：
          <code>RANGE BETWEEN INTERVAL 182 DAY PRECEDING AND INTERVAL 7 DAY PRECEDING</code>
          ，正好是本周之前的 26 个完整的周，不含本周。
        </li>
        <li>
          回看窗口原来设的是 52 周，后来改成 26 周：预热期也只需要 26
          周，能多留下半年可以分析的数据。
        </li>
        <li>
          占比按销量（件数）算，不按人数算：一位批发客户一次就买几千件，按人数算会严重低估他们的影响。
        </li>
        <li>
          这家店很多客户是批发商，所以"高频客户"更接近"稳定进货的批发商"，不是零售意义上的忠实顾客。
        </li>
      </ul>
    ),
  },

  // -------------------------------------------------------------------
  retention: {
    heading: '回头客：第一次买之后，还有多少人会再来',
    intro: (
      <p>
        把客户按第一次购买的月份分组，这样的一组叫"同期群"。再看每一组在之后的每个月里，有多少人回来买过东西。例如
        2010 年 3 月第一次购买的客户，"第 5 个月"指的是 2010 年 8 月。
      </p>
    ),
    curveTitle: `首购后第 ${firstRetention.months_since_first} 个月有 ${formatPercent(firstRetention.weighted_retention_pct)} 的客户回来，第 ${lowestRetention.months_since_first} 个月降到 ${formatPercent(lowestRetention.weighted_retention_pct)}，第 ${lastRetention.months_since_first} 个月回升到 ${formatPercent(lastRetention.weighted_retention_pct)}`,
    curveSubtitle: '横轴是首购后的第几个月，纵轴是留存率（%）；各同期群按人数加权平均',
    curveNotes: (
      <>
        <p>
          第 {lastRetention.months_since_first}{' '}
          个月的回升，可能是首购满一年后的周年回购，加上秋季旺季。这只是推测，还没有检验。
        </p>
        <p>
          计算时去掉了 2009 年 12 月的同期群（原因见下图）和只有 {lastMonthDays}{' '}
          天数据的 2011 年 12 月；每个月份至少有 3 个同期群才画出来。
        </p>
      </>
    ),
    curveTooltip: (row) => [
      { key: 'retention', label: '加权留存率', value: formatPercent(row.weighted_retention_pct) },
      { key: 'cohorts', label: '同期群', value: `${row.n_cohorts} 个` },
      { key: 'customers', label: '客户', value: `${formatInteger(row.n_customers)} 位` },
    ],
    monthLabel: (month) => `首购后第 ${month} 个月`,
    curveTableColumns: {
      month: '首购后第几个月',
      cohorts: '同期群个数',
      customers: '客户数',
      retention: '加权留存率',
    },

    heatmapTitle: `2009 年 12 月这一组，第 1 个月的留存率是 ${formatPercent(leftCensoredMonthOne)}，比其他组的 ${formatPercent(retentionByMonth[1])} 高得多`,
    heatmapSubtitle: '每一格是一个同期群在首购后第 n 个月的留存率，颜色越深，回来的人越多',
    heatmapNotes: (
      <p>
        原因是左截断：数据从 2009 年 12 月开始，这个月"第一次购买"的客户里，混着更早就买过的老客户，他们本来就更可能回来（表中标 *）。2011
        年 12 月只有 {lastMonthDays} 天数据，不画。
      </p>
    ),
    hoverPrompt: '把鼠标移到格子上（手机上点一下格子），可以看到具体数字。',
    cellReadout: (cell) =>
      `${formatMonthLabel(cell.cohort_month)}首购的 ${formatInteger(cell.cohort_size)} 位客户，第 ${cell.months_since_first} 个月有 ${formatInteger(cell.n_active_customers)} 位回来购买（${formatPercent(cell.retention_pct)}）`,
    cohortColumn: '首购月份',
    sizeColumn: '人数',
    monthsHeader: '首购后第几个月',
    cohortLabel: (cohortMonth, isLeftCensored) =>
      isLeftCensored ? `${cohortMonth.slice(0, 7)} *` : cohortMonth.slice(0, 7),
    rampLabel: (lower, upper) => {
      if (lower === null) {
        return `< ${upper}%`
      }
      if (upper === null) {
        return `≥ ${lower}%`
      }
      return `${lower}–${upper}%`
    },

    method: (
      <ul>
        <li>留存率 = 第 n 个月有购买的人数 ÷ 这一组的总人数。"第 n 个月"按自然月算，不按 30 天算。</li>
        <li>加权平均：人数多的同期群权重大，避免几十人的小组把结果拉偏。</li>
        <li>这里的"回来"指这个月有过任何一次购买，不管买多少。</li>
      </ul>
    ),
  },

  // -------------------------------------------------------------------
  basket: {
    heading: '一起买：哪些商品常出现在同一张订单里',
    intro: (
      <p>
        批发客户一次会买很多种商品：每张订单平均有 {basketSummary.avg_items_per_invoice}{' '}
        种不同的商品，中位数是 {formatInteger(basketSummary.median_items_per_invoice)}{' '}
        种。在至少 1% 的订单里出现过的商品有 {formatInteger(basketSummary.n_frequent_products)}{' '}
        个；把它们两两配对，同时出现在至少 1% 订单里的有 {formatInteger(basketSummary.n_pairs)}{' '}
        对。
      </p>
    ),
    tableTitle: '关联最强的组合，几乎都是同一系列的不同款式',
    tableSubtitle: `按提升度从高到低的前 ${basketTopPairs.length} 对`,
    tableColumns: {
      productA: '商品 A',
      productB: '商品 B',
      together: '同时出现的订单',
      lift: '提升度',
      confidenceAB: '有 A 的订单里也有 B',
      confidenceBA: '有 B 的订单里也有 A',
    },
    notes: (
      <>
        <p>
          提升度 {formatDecimal(strongestPair.lift)} 的意思是：
          <ProductName>{strongestPair.name_a}</ProductName> 和{' '}
          <ProductName>{strongestPair.name_b}</ProductName>{' '}
          同时出现的订单比例，是"两者互不相关"时预期比例的 {formatDecimal(strongestPair.lift)} 倍。
        </p>
        <p>
          这些规则只说明"经常一起出现"，不说明"买了 A 所以买
          B"。批发商成套进货很常见；这些商品的需求是否联动，要等算出每周销量后，用相关系数再检验。
        </p>
      </>
    ),
    method: (
      <ul>
        <li>支持度 = 同时有 A 和 B 的订单数 ÷ 全部订单数。</li>
        <li>置信度（A → B）= 同时有 A 和 B 的订单数 ÷ 有 A 的订单数。</li>
        <li>提升度 = 置信度（A → B）÷ 有 B 的订单比例；等于 1 表示两者互不相关。</li>
        <li>一张订单里同一件商品出现好几行，只算一次。</li>
      </ul>
    ),
  },

  // -------------------------------------------------------------------
  timeline: {
    heading: '时间轴与样本：哪些周能用，哪些商品进入分析',
    intro: (
      <>
        <p>
          需求分析按周来做，所以先要定一张周历：每周从周一开始，这家店正常每周营业{' '}
          {normalTradingDays} 天。有三种特殊的周要单独处理：
        </p>
        <ul>
          <li>
            <strong>停业的周</strong>记为缺失，不能当成"这周卖了 0
            件"，否则需求的波动会被算大。
          </li>
          <li>
            <strong>营业天数少的周</strong>（不超过 {normalTradingDays - 2}{' '}
            天，比如圣诞前后、复活节）保留，但加标记。
          </li>
          <li>
            <strong>数据首尾不完整的两周</strong>直接去掉。
          </li>
        </ul>
      </>
    ),
    calendarTitle: `${formatInteger(
      Object.values(weekCategoryCounts).reduce((sum, count) => sum + count, 0),
    )} 周里，预热期之后可以用来分析的有 ${weekCategoryCounts.usable} 周`,
    calendarSubtitle: '每一格是一周，每一行是一年',
    calendarLegend: {
      usable: `预热期后可分析（${weekCategoryCounts.usable} 周）`,
      warmup: `预热期（${weekCategoryCounts.warmup} 周）`,
      closed: `停业，记为缺失（${weekCategoryCounts.closed} 周）`,
      edge: `首末不完整，删除（${weekCategoryCounts.edge} 周）`,
      partial: `营业天数少，保留并标记（${partialWeekCount} 周，格子中间有白点）`,
    },
    calendarNotes: (
      <p>
        预热期是前 {warmupWeekCount} 周，其中 {warmupEdgeWeekCount} 周是数据的第一周、
        {warmupClosedWeekCount} 周停业，所以图中预热期的格子是 {weekCategoryCounts.warmup} 个。
      </p>
    ),
    calendarAriaLabel: `周历：预热期后可分析 ${weekCategoryCounts.usable} 周，预热期 ${weekCategoryCounts.warmup} 周，停业 ${weekCategoryCounts.closed} 周，首末不完整 ${weekCategoryCounts.edge} 周。`,
    weekCategoryNames: {
      usable: '预热期后可分析',
      warmup: '预热期',
      closed: '停业，记为缺失',
      edge: '首末不完整，删除',
    },
    partialSuffix: '；营业天数少',
    weekCellTitle: (week, categoryName, isPartial) =>
      `${week.week_start} 这一周：${categoryName}，营业 ${week.n_trading_days} 天${isPartial ? '（营业天数少）' : ''}`,
    monthTick: (month) => `${month}月`,
    specialWeeksTitle: '特殊的周',
    specialWeeksColumns: {
      week: '周（周一）',
      days: '营业天数',
      category: '类别',
    },

    sampleTitle: `至少 ${mainSample.min_weeks_with_sales} 周有销量的 ${formatInteger(mainSample.n_products_included)} 个商品进入主样本，覆盖预热期后 ${formatPercent(100 - mainSample.pct_post_warmup_quantity_excluded)} 的销量`,
    sampleSubtitle: `预热期后一共 ${mainSample.n_post_warmup_weeks_available} 周；"有销量的周"指这一周至少卖出 1 件`,
    sampleNames: {
      main: '主样本',
      robust: '稳健性样本',
    },
    sampleRule: (row) => `预热期后至少 ${row.min_weeks_with_sales} 周有销量`,
    sampleTableColumns: {
      sample: '样本',
      rule: '门槛',
      included: '进入的商品',
      excluded: '排除的商品',
      noSales: '其中预热期后没卖过',
      excludedShare: '排除部分占预热期后销量',
    },
    sampleNotes: (
      <p>
        很多商品只卖过几周，算不出稳定的需求特征，所以只分析卖得足够久的商品。被排除的{' '}
        {formatInteger(mainSample.n_products_excluded)} 个商品数量虽多，只占预热期后销量的{' '}
        {formatPercent(mainSample.pct_post_warmup_quantity_excluded)}。门槛提高到{' '}
        {robustSample.min_weeks_with_sales} 周的稳健性样本还剩{' '}
        {formatInteger(robustSample.n_products_included)} 个商品，用来检查结论会不会因为门槛而变。
      </p>
    ),

    explorerHeading: '看一件商品的周需求',
    explorerIntro: (
      <p>
        下面可以选一件商品，看它每周卖了多少。列表里是预热期后销量最高的{' '}
        {explorerReasonCounts.top_volume ?? 0} 个商品、清仓式大单最多的{' '}
        {explorerReasonCounts.bulk_orders ?? 0} 个商品，和{' '}
        {explorerReasonCounts.zero_fill_example ?? 0} 个说明补零规则的例子。
      </p>
    ),
    explorerSelectLabel: '选择商品',
    explorerReasonGroups: {
      top_volume: '预热期后销量最高',
      bulk_orders: '清仓式大单最多',
      zero_fill_example: '补零规则的例子',
    },
    explorerTitle: (product) => `${product.stock_code} ${product.description}`,
    explorerSubtitle: '每周销量（件）',
    explorerSummary: (product) => {
      const window = `第一次有销量是 ${formatDateLong(product.first_sale_week)}这一周，最后一次是 ${formatDateLong(product.last_sale_week)}这一周。`
      const sample = `预热期后有 ${product.n_weeks_with_sales_post_warmup} 周有销量，${product.in_main_sample ? '进入主样本' : '不在主样本里'}。`
      const bulk =
        product.total_bulk_units > 0
          ? `其中 ${formatInteger(product.total_bulk_units)} 件是清仓式大单。`
          : '其中没有清仓式大单。'
      return `${window}${sample}这段时间一共卖出 ${formatInteger(product.total_units)} 件，${bulk}`
    },
    explorerReasonNotes: {
      zero_fill_example: (product) =>
        `这件商品 ${formatMonthLabel(product.first_sale_week)}才开始卖，之前的空白不代表"卖了 0 件"。`,
    },
    explorerLegend: {
      regular: '普通销量',
      bulk: '清仓式大单（已标记，未删除）',
    },
    explorerAreaLabels: {
      warmup: '预热期',
      beforeFirstSale: '第一次销售之前',
      afterLastSale: '最后一次销售之后',
    },
    explorerTooltip: {
      units: '销量',
      bulk: '其中清仓式大单',
      outside: '不在在售区间内，不补零',
    },
    explorerNotes: (
      <p>
        从第一次到最后一次有销量的这段时间里，没卖出的周记为
        0；这段时间之外不补零，因为那时商品可能还没上架，或者已经下架。灰底是预热期。
      </p>
    ),

    method: (
      <ul>
        <li>
          营业天数按这一周里有交易的日期数来算；停业周营业 0 天，所以记为缺失。
        </li>
        <li>
          要注意："最后一次有销量"要看完全部数据才知道。按这个区间补零的序列，只适合描述需求特征；做预测和库存回测时，要改成一直补零到数据结束，否则会用到未来的信息。
        </li>
        <li>
          主样本门槛 {mainSample.min_weeks_with_sales} 周约等于半年；稳健性样本的{' '}
          {robustSample.min_weeks_with_sales} 周，约等于预热期后{' '}
          {mainSample.n_post_warmup_weeks_available} 周的一半。
        </li>
      </ul>
    ),
  },

  // -------------------------------------------------------------------
  nextSteps: {
    heading: '还没做完的部分',
    intro: (
      <p>
        下面这些步骤还没有结果，所以页面上没有放任何数字。每完成一步，就把真实结果补进来。
      </p>
    ),
    roadmap: [
      {
        title: '商品的买家构成',
        body: '每件商品每周，高频、复购、新客各贡献了多少销量，以及有客户编号的销量覆盖了多少。',
        status: 'next',
      },
      {
        title: '需求特征',
        body: '每件商品周需求的均值、变异系数（CV）和平均需求间隔（ADI），按 Syntetos–Boylan 方法分成平稳、波动、间歇、块状四类。',
        status: 'planned',
      },
      {
        title: '买家构成和需求波动的关系',
        body: '在控制总销量之后，看买家构成能不能帮助解释需求的波动，或者预测误差的大小。',
        status: 'planned',
      },
      {
        title: '需求预测',
        body: '移动平均、指数平滑、Croston 等简单方法，对比只用销量特征的 LightGBM 和加入买家构成的 LightGBM；按时间滚动回测，再用 SHAP 看买家构成起了多大作用。',
        status: 'planned',
      },
      {
        title: '库存回测',
        body: '用报童模型和基础库存策略逐周回放历史，比较"只看总销量"和"加入买家构成"两种做法的缺货率、满足率和库存成本。成本参数是假设值，会做敏感性分析。',
        status: 'planned',
      },
      {
        title: 'What-if 模拟器',
        body: '在网页上调整缺货成本、持有成本和补货周期，直接看库存策略怎么变。',
        status: 'planned',
      },
    ],
    limitationsHeading: '目前已知的局限',
    limitations: [
      '这是观察数据，只能说明"相关"，不能说明"导致"。',
      '左截断：数据从 2009 年 12 月开始，最早的"新客"里混着老客户。预热期能减轻这个问题，但不能完全消除。',
      `${formatPercent(facts.pct_rows_no_customer_id)} 的行没有客户编号（占件数 ${formatPercent(facts.pct_units_no_customer_id)}），买家构成只能用有编号的销量来算。`,
      '新客的销量和清仓式大单搅在一起（见"谁在买"一节最后）。',
      '这是一家以礼品批发为主的网店，结论能不能推广到面向个人消费者的电商，需要别的数据来验证。',
    ],
  },

  // -------------------------------------------------------------------
  footer: {
    source: (
      <>
        数据：Chen, D. (2012). <a href={UCI_URL}>Online Retail II</a> [Dataset]. UCI Machine
        Learning Repository. <a href={DATASET_DOI_URL}>https://doi.org/10.24432/C5CG6D</a>
        。数据按 CC BY 4.0 许可使用。
      </>
    ),
    reproducibility: (
      <>
        页面上的数字都由仓库里的 SQL 生成：<code>sql/02</code> 到 <code>sql/06</code>{' '}
        是分析，<code>sql/90_site_export.sql</code> 把结果整理成网页用的文件。
      </>
    ),
    builtWith: '纯静态网站，用 React、Vite 和 Recharts 搭建。',
  },
}
