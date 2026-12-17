import { CartesianGrid, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts'
import { retentionCurve } from '../lib/data.js'
import { INK, PAPER, RETENTION_LINE } from '../lib/colors.js'
import { formatPercent } from '../lib/format.js'
import { TooltipBox } from '../components/TooltipBox.jsx'
import { useText } from '../content/index.js'
import { AXIS_LINE, AXIS_TICK, CHART_MARGIN, GRID_STROKE } from './chartTheme.js'

const months = retentionCurve.map((row) => row.months_since_first)
const retentionValues = retentionCurve.map((row) => row.weighted_retention_pct)

// 纵轴从 0 开始，上限取到 5 的倍数，刻度每 5% 一格
const yAxisMax = Math.ceil(Math.max(...retentionValues) / 5) * 5
const yAxisTicks = []
for (let tick = 0; tick <= yAxisMax; tick += 5) {
  yAxisTicks.push(tick)
}

// 只给三个点标数字：第一个月、最低的月份、最后一个月（标题里说的就是这三个）
const lowestRow = retentionCurve.reduce((lowest, row) =>
  row.weighted_retention_pct < lowest.weighted_retention_pct ? row : lowest,
)
const labelledMonths = new Set([
  months[0],
  lowestRow.months_since_first,
  months[months.length - 1],
])

// 每个数据点：一个带纸色描边的小圆点；需要标注的点在上方写上数值
function RetentionDot({ cx, cy, payload }) {
  const isLabelled = labelledMonths.has(payload.months_since_first)

  return (
    <g>
      <circle cx={cx} cy={cy} r={4} fill={RETENTION_LINE} stroke={PAPER} strokeWidth={2} />
      {isLabelled ? (
        <text x={cx} y={cy - 12} textAnchor="middle" className="chart-direct-label">
          {formatPercent(payload.weighted_retention_pct)}
        </text>
      ) : null}
    </g>
  )
}

function RetentionTooltip({ active, payload }) {
  const text = useText()

  if (!active || !payload || payload.length === 0) {
    return null
  }

  const row = payload[0].payload

  return (
    <TooltipBox
      title={text.retention.monthLabel(row.months_since_first)}
      rows={text.retention.curveTooltip(row)}
    />
  )
}

// 加权平均留存曲线：首购后第 1 到第 12 个月
export function RetentionCurveChart() {
  return (
    <div className="chart" style={{ height: 300 }}>
      <ResponsiveContainer width="100%" height="100%">
        <LineChart data={retentionCurve} margin={{ ...CHART_MARGIN, top: 28 }}>
          <CartesianGrid vertical={false} stroke={GRID_STROKE} />
          <XAxis
            dataKey="months_since_first"
            type="number"
            domain={['dataMin', 'dataMax']}
            ticks={months}
            padding={{ left: 16, right: 16 }}
            tick={AXIS_TICK}
            tickLine={false}
            axisLine={AXIS_LINE}
          />
          <YAxis
            domain={[0, yAxisMax]}
            ticks={yAxisTicks}
            tickFormatter={(value) => `${value}%`}
            tick={AXIS_TICK}
            tickLine={false}
            axisLine={false}
            width={44}
          />
          <Tooltip
            content={(props) => <RetentionTooltip {...props} />}
            cursor={{ stroke: INK, strokeWidth: 1 }}
            isAnimationActive={false}
          />
          <Line
            type="linear"
            dataKey="weighted_retention_pct"
            stroke={RETENTION_LINE}
            strokeWidth={2}
            dot={({ cx, cy, payload, index }) => (
              <RetentionDot key={index} cx={cx} cy={cy} payload={payload} />
            )}
            activeDot={{ r: 6, fill: RETENTION_LINE, stroke: PAPER, strokeWidth: 2 }}
            isAnimationActive={false}
          />
        </LineChart>
      </ResponsiveContainer>
    </div>
  )
}
