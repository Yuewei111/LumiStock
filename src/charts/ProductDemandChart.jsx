import {
  Bar,
  BarChart,
  CartesianGrid,
  ReferenceArea,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts'
import { weekCalendar } from '../lib/data.js'
import { DEMAND, INK, INK_MUTED, PAPER, RULE_STRONG } from '../lib/colors.js'
import { formatCompact, formatInteger } from '../lib/format.js'
import { useNarrowScreen } from '../lib/useNarrowScreen.js'
import { TooltipBox } from '../components/TooltipBox.jsx'
import { useText } from '../content/index.js'
import {
  AXIS_LINE,
  AXIS_TICK,
  CHART_MARGIN,
  GRID_STROKE,
  formatQuarterTick,
  isHalfYearStartWeek,
  isQuarterStartWeek,
} from './chartTheme.js'

// 横轴：除首末两周以外的全部周。每件商品都用同一条横轴，方便互相比较。
const axisWeeks = weekCalendar.filter((week) => !week.is_edge_week)
const axisWeekStarts = axisWeeks.map((week) => week.week_start)
// 刻度：宽屏每季度一个，手机上每半年一个
const quarterTickWeeks = axisWeekStarts.filter(isQuarterStartWeek)
const halfYearTickWeeks = axisWeekStarts.filter(isHalfYearStartWeek)
const firstAxisWeek = axisWeekStarts[0]
const lastAxisWeek = axisWeekStarts[axisWeekStarts.length - 1]
const lastWarmupWeek = axisWeeks.filter((week) => week.is_warmup).at(-1).week_start

function previousAxisWeek(weekStart) {
  return axisWeekStarts[axisWeekStarts.indexOf(weekStart) - 1]
}

function nextAxisWeek(weekStart) {
  return axisWeekStarts[axisWeekStarts.indexOf(weekStart) + 1]
}

// 把一件商品的周销量对齐到整条横轴上，每周一行：
//   停业周：没有柱子
//   在售区间外：没有柱子（不补零）
//   在售区间内：普通销量 = 总销量 − 清仓式大单，两段叠在一起
function buildChartRows(product) {
  const salesByWeek = new Map(product.weeks.map((week) => [week.week_start, week]))

  return axisWeeks.map((calendarWeek) => {
    const sales = salesByWeek.get(calendarWeek.week_start)
    const emptyRow = { week_start: calendarWeek.week_start, regular: null, bulk: null }

    if (calendarWeek.is_store_closed) {
      return { ...emptyRow, status: 'closed' }
    }
    if (!sales || sales.units === null) {
      return { ...emptyRow, status: 'outside' }
    }
    return {
      week_start: calendarWeek.week_start,
      status: 'selling',
      units: sales.units,
      regular: sales.units - sales.bulk_units,
      bulk: sales.bulk_units,
    }
  })
}

function DemandTooltip({ active, payload }) {
  const text = useText()

  if (!active || !payload || payload.length === 0) {
    return null
  }

  const row = payload[0].payload
  const title = text.common.weekTitle(row)
  const labels = text.timeline.explorerTooltip

  if (row.status === 'closed') {
    return <TooltipBox title={title} rows={[]} note={text.common.storeClosed} />
  }
  if (row.status === 'outside') {
    return <TooltipBox title={title} rows={[]} note={labels.outside} />
  }

  const rows = [
    {
      key: 'units',
      label: labels.units,
      value: `${formatInteger(row.units)} ${text.common.unitsSuffix}`,
    },
  ]
  if (row.bulk > 0) {
    rows.push({
      key: 'bulk',
      label: labels.bulk,
      value: `${formatInteger(row.bulk)} ${text.common.unitsSuffix}`,
    })
  }

  return <TooltipBox title={title} rows={rows} />
}

// 一件商品每周的销量柱状图。清仓式大单用斜线纹理画在普通销量上面。
export function ProductDemandChart({ product }) {
  const text = useText()
  const areaLabels = text.timeline.explorerAreaLabels
  const rows = buildChartRows(product)
  const isNarrow = useNarrowScreen()
  const tickWeeks = isNarrow ? halfYearTickWeeks : quarterTickWeeks

  const hasGapBeforeFirstSale = product.first_sale_week > firstAxisWeek
  const hasGapAfterLastSale = product.last_sale_week < lastAxisWeek

  // 区域标签放在图的上方（position: 'top'），不会压在柱子上
  function areaLabel(value) {
    return { value, position: 'top', fill: INK_MUTED, fontSize: 12 }
  }

  return (
    <div className="chart" style={{ height: 300 }}>
      <ResponsiveContainer width="100%" height="100%">
        <BarChart data={rows} margin={{ ...CHART_MARGIN, top: 28 }} barCategoryGap="12%">
          <defs>
            <pattern
              id="bulk-hatch"
              width="4"
              height="4"
              patternUnits="userSpaceOnUse"
              patternTransform="rotate(45)"
            >
              <rect width="4" height="4" fill={PAPER} />
              <rect width="1.6" height="4" fill={DEMAND} />
            </pattern>
          </defs>
          <CartesianGrid vertical={false} stroke={GRID_STROKE} />
          <ReferenceArea
            x1={firstAxisWeek}
            x2={lastWarmupWeek}
            fill={INK}
            fillOpacity={0.07}
            stroke="none"
            label={areaLabel(areaLabels.warmup)}
          />
          {hasGapBeforeFirstSale ? (
            <ReferenceArea
              x1={firstAxisWeek}
              x2={previousAxisWeek(product.first_sale_week)}
              fill="none"
              stroke={RULE_STRONG}
              strokeDasharray="3 3"
              label={areaLabel(areaLabels.beforeFirstSale)}
            />
          ) : null}
          {hasGapAfterLastSale ? (
            <ReferenceArea
              x1={nextAxisWeek(product.last_sale_week)}
              x2={lastAxisWeek}
              fill="none"
              stroke={RULE_STRONG}
              strokeDasharray="3 3"
              label={areaLabel(areaLabels.afterLastSale)}
            />
          ) : null}
          <XAxis
            dataKey="week_start"
            ticks={tickWeeks}
            interval={0}
            tickFormatter={formatQuarterTick}
            tick={AXIS_TICK}
            tickLine={false}
            axisLine={AXIS_LINE}
          />
          <YAxis
            tickFormatter={formatCompact}
            allowDecimals={false}
            tick={AXIS_TICK}
            tickLine={false}
            axisLine={false}
            width={52}
          />
          <Tooltip
            content={(props) => <DemandTooltip {...props} />}
            cursor={{ fill: INK, fillOpacity: 0.06 }}
            isAnimationActive={false}
          />
          <Bar dataKey="regular" stackId="units" fill={DEMAND} isAnimationActive={false} />
          <Bar dataKey="bulk" stackId="units" fill="url(#bulk-hatch)" isAnimationActive={false} />
        </BarChart>
      </ResponsiveContainer>
    </div>
  )
}
