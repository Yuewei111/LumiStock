import { cleaningLog } from '../lib/data.js'
import { useText } from '../content/index.js'

// 清洗日志里，三种口径各对应哪个字段
const METRIC_FIELDS = {
  rows: 'rows_removed',
  units: 'quantity_removed',
  revenue: 'revenue_removed',
}

// 第 0 步是原始数据，不是删除步骤，不画
const removalSteps = cleaningLog.filter((row) => row.step_no > 0)

// 横向条形图：每一步删掉了多少。
// 用普通的 HTML 元素来画：条的位置和长度，都按"这个数在整个范围里占百分之几"来算。
// 件数和金额会出现负数（删掉的是负数量、负金额的行），所以要先算出 0 刻度在哪里。
export function CleaningStepsChart({ metric }) {
  const text = useText()
  const field = METRIC_FIELDS[metric]

  const values = removalSteps.map((row) => row[field])
  const lowest = Math.min(0, ...values)
  const highest = Math.max(0, ...values)
  const range = highest - lowest

  // 把一个数值换算成横向位置：0% 是最左边，100% 是最右边
  function toPercent(value) {
    return ((value - lowest) / range) * 100
  }

  const zeroPosition = toPercent(0)

  return (
    <ol className="step-bars">
      {removalSteps.map((row) => {
        const value = row[field]
        const barStart = toPercent(Math.min(0, value))
        const barWidth = toPercent(Math.max(0, value)) - barStart
        const barClass = value < 0 ? 'step-bar is-negative' : 'step-bar'

        return (
          <li key={row.step_no} className="step-bars-row">
            <span className="step-bars-label">
              <span className="step-bars-number">{row.step_no}</span>
              {text.cleaning.stepLabels[row.step_no]}
            </span>
            <span className="step-bars-track" aria-hidden="true">
              <span className="step-bars-zero" style={{ left: `${zeroPosition}%` }} />
              {value !== 0 ? (
                <span
                  className={barClass}
                  style={{ left: `${barStart}%`, width: `${barWidth}%` }}
                />
              ) : null}
            </span>
            <span className="step-bars-value">
              {text.cleaning.formatMetricValue(metric, value)}
            </span>
          </li>
        )
      })}
    </ol>
  )
}
