import {
  Area,
  AreaChart,
  CartesianGrid,
  ReferenceArea,
  ReferenceLine,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts'
import { facts, weeklySegments } from '../lib/data.js'
import { INK, INK_MUTED, PAPER, SEGMENT_COLORS, SEGMENT_ORDER } from '../lib/colors.js'
import {
  formatCompact,
  formatInteger,
  formatPercent,
  timestampToIsoDate,
  toTimestamp,
} from '../lib/format.js'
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
import { useNarrowScreen } from '../lib/useNarrowScreen.js'

// 首末两周数据不完整，不画。横轴用时间戳，按真实的时间间隔排布。
// 停业周四类客户都是 null：Recharts 遇到整组都是 null 的点会断开，不会画成 0。
const chartRows = weeklySegments
  .filter((week) => !week.is_edge_week)
  .map((week) => ({ ...week, time: toTimestamp(week.week_start) }))

// 刻度：宽屏每季度一个，手机上每半年一个
const quarterTicks = chartRows
  .filter((week) => isQuarterStartWeek(week.week_start))
  .map((week) => week.time)
const halfYearTicks = chartRows
  .filter((week) => isHalfYearStartWeek(week.week_start))
  .map((week) => week.time)

const firstWeekTime = chartRows[0].time
const warmupEndTime = toTimestamp(facts.warmup_end)

function weekTotal(week) {
  return SEGMENT_ORDER.reduce((sum, segment) => sum + week[segment], 0)
}

// 悬停提示：这一周四类客户各卖了多少件、各占多少
function WeeklyTooltip({ active, payload }) {
  const text = useText()

  if (!active || !payload || payload.length === 0) {
    return null
  }

  const week = payload[0].payload
  const title = text.common.weekTitle(week)

  if (week.is_store_closed) {
    return <TooltipBox title={title} rows={[]} note={text.common.storeClosed} />
  }

  const total = weekTotal(week)
  const rows = SEGMENT_ORDER.map((segment) => ({
    key: segment,
    color: SEGMENT_COLORS[segment],
    label: text.segments.shortNames[segment],
    value: `${formatInteger(week[segment])} ${text.common.unitsSuffix} · ${formatPercent((100 * week[segment]) / total, 1)}`,
  }))
  rows.push({
    key: 'total',
    label: text.common.total,
    value: `${formatInteger(total)} ${text.common.unitsSuffix}`,
  })

  return <TooltipBox title={title} rows={rows} />
}

// 每周销量按客户类别堆叠的面积图。
// mode = 'units'：纵轴是件数；mode = 'share'：每周都拉伸到 100%，看构成怎么变。
export function WeeklySegmentsChart({ mode }) {
  const text = useText()
  const isShare = mode === 'share'
  const isNarrow = useNarrowScreen()
  const xTicks = isNarrow ? halfYearTicks : quarterTicks

  function formatYTick(value) {
    if (isShare) {
      return `${Math.round(value * 100)}%`
    }
    return formatCompact(value)
  }

  return (
    <div className="chart" style={{ height: 340 }}>
      <ResponsiveContainer width="100%" height="100%">
        <AreaChart
          data={chartRows}
          stackOffset={isShare ? 'expand' : 'none'}
          margin={{ ...CHART_MARGIN, top: 28 }}
        >
          <CartesianGrid vertical={false} stroke={GRID_STROKE} />
          {/* 预热期：在面积图上面盖一层半透明的纸色，让这一段颜色变浅。
              zIndex 150 比面积图（100）高，所以盖在上面；
              "占比"模式下面积图铺满整个高度，灰色底纹会被挡住，所以不用底纹 */}
          <ReferenceArea
            x1={firstWeekTime}
            x2={warmupEndTime}
            fill={PAPER}
            fillOpacity={0.55}
            stroke="none"
            zIndex={150}
            label={{
              value: text.customers.warmupLabel,
              position: 'top',
              fill: INK_MUTED,
              fontSize: 12,
            }}
          />
          {/* 预热期结束的分界线 */}
          <ReferenceLine
            x={warmupEndTime}
            stroke={INK_MUTED}
            strokeDasharray="3 3"
            strokeWidth={1}
          />
          <XAxis
            dataKey="time"
            type="number"
            domain={['dataMin', 'dataMax']}
            ticks={xTicks}
            tickFormatter={(time) => formatQuarterTick(timestampToIsoDate(time))}
            tick={AXIS_TICK}
            tickLine={false}
            axisLine={AXIS_LINE}
          />
          <YAxis
            tickFormatter={formatYTick}
            tick={AXIS_TICK}
            tickLine={false}
            axisLine={false}
            width={52}
          />
          <Tooltip
            content={(props) => <WeeklyTooltip {...props} />}
            cursor={{ stroke: INK, strokeWidth: 1 }}
            isAnimationActive={false}
          />
          {SEGMENT_ORDER.map((segment) => (
            <Area
              key={segment}
              type="linear"
              dataKey={segment}
              name={text.segments.shortNames[segment]}
              stackId="segments"
              fill={SEGMENT_COLORS[segment]}
              fillOpacity={1}
              stroke={PAPER}
              strokeWidth={1}
              connectNulls={false}
              activeDot={false}
              isAnimationActive={false}
            />
          ))}
        </AreaChart>
      </ResponsiveContainer>
    </div>
  )
}
