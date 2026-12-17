import { useState } from 'react'
import { cohortRetention } from '../lib/data.js'
import { SEQUENTIAL_BLUES } from '../lib/colors.js'
import { formatInteger, formatPercent } from '../lib/format.js'
import { useText } from '../content/index.js'

// 颜色分档的边界：< 5%、5–10%、…、30–35%、≥ 35%，一共 8 档，对应 8 个由浅到深的蓝色
const BIN_EDGES = [5, 10, 15, 20, 25, 30, 35]

function colorForRetention(pct) {
  const binIndex = BIN_EDGES.filter((edge) => pct >= edge).length
  return SEQUENTIAL_BLUES[binIndex]
}

// 每个同期群的人数、是否左截断：从"第 0 个月"那一行读
const cohortInfo = new Map(
  cohortRetention
    .filter((row) => row.months_since_first === 0)
    .map((row) => [row.cohort_month, row]),
)

// 只画首购之后、月份完整的格子：
// 第 0 个月一定是 100%，不画；2011 年 12 月只有几天数据，不画
const cells = cohortRetention.filter(
  (row) => row.months_since_first > 0 && !row.is_partial_month,
)
const cohorts = [...new Set(cells.map((row) => row.cohort_month))].sort()
const maxMonth = Math.max(...cells.map((row) => row.months_since_first))
const months = Array.from({ length: maxMonth }, (_, index) => index + 1)
const cellLookup = new Map(
  cells.map((row) => [`${row.cohort_month}|${row.months_since_first}`, row]),
)

// 图例的 8 档：每档的下限和上限（第一档没有下限，最后一档没有上限）
const rampBins = SEQUENTIAL_BLUES.map((color, index) => ({
  color,
  lower: index === 0 ? null : BIN_EDGES[index - 1],
  upper: index === BIN_EDGES.length ? null : BIN_EDGES[index],
}))

// 同期群留存热力图：每一行是一个首购月份，每一列是首购后的第几个月。
// 用 HTML 表格来画：每个格子的背景色表示留存率高低，格子里藏着数字给读屏软件读。
export function RetentionHeatmap() {
  const text = useText()
  const [selectedCell, setSelectedCell] = useState(null)

  return (
    <div className="heatmap">
      <p className="heatmap-readout">
        {selectedCell ? text.retention.cellReadout(selectedCell) : text.retention.hoverPrompt}
      </p>
      <div className="table-scroll">
        <table className="heatmap-table">
          <thead>
            <tr>
              <th scope="col" rowSpan={2} className="heatmap-corner">
                {text.retention.cohortColumn}
              </th>
              <th scope="col" rowSpan={2} className="heatmap-size-header">
                {text.retention.sizeColumn}
              </th>
              <th scope="colgroup" colSpan={months.length} className="heatmap-months-header">
                {text.retention.monthsHeader}
              </th>
            </tr>
            <tr>
              {months.map((month) => (
                <th key={month} scope="col" className="heatmap-month">
                  {month}
                </th>
              ))}
            </tr>
          </thead>
          <tbody onMouseLeave={() => setSelectedCell(null)}>
            {cohorts.map((cohort) => {
              const info = cohortInfo.get(cohort)

              return (
                <tr key={cohort}>
                  <th scope="row" className="heatmap-cohort">
                    {text.retention.cohortLabel(cohort, info.is_left_censored_cohort)}
                  </th>
                  <td className="heatmap-size">{formatInteger(info.cohort_size)}</td>
                  {months.map((month) => {
                    const cell = cellLookup.get(`${cohort}|${month}`)

                    if (!cell) {
                      return <td key={month} className="heatmap-cell is-empty" />
                    }

                    return (
                      <td
                        key={month}
                        className="heatmap-cell"
                        style={{ background: colorForRetention(cell.retention_pct) }}
                        onMouseEnter={() => setSelectedCell(cell)}
                        onClick={() => setSelectedCell(cell)}
                      >
                        <span className="visually-hidden">{formatPercent(cell.retention_pct)}</span>
                      </td>
                    )
                  })}
                </tr>
              )
            })}
          </tbody>
        </table>
      </div>
      <ul className="ramp-legend">
        {rampBins.map((bin) => (
          <li key={bin.color} className="legend-item">
            <span className="legend-swatch" style={{ background: bin.color }} aria-hidden="true" />
            <span>{text.retention.rampLabel(bin.lower, bin.upper)}</span>
          </li>
        ))}
      </ul>
    </div>
  )
}
