import { Fragment } from 'react'
import { weekCalendar, weekCategory } from '../lib/data.js'
import { useText } from '../content/index.js'

// 横轴上标出的月份：每个季度的第一个月
const MONTH_TICKS = [1, 4, 7, 10]

const DAY_IN_MS = 24 * 60 * 60 * 1000

// 一年中的第几天（1 月 1 日是第 1 天）
function dayOfYear(isoDate) {
  const timestamp = Date.parse(`${isoDate}T00:00:00Z`)
  const year = Number(isoDate.slice(0, 4))
  const startOfYear = Date.UTC(year, 0, 1)
  return Math.floor((timestamp - startOfYear) / DAY_IN_MS) + 1
}

// 这一周放在这一行的第几列（0 到 52）：按这一周的周一是这一年的第几天来算。
// 相邻两周正好差 7 天，所以不会有两周挤在同一列。
function weekColumn(isoDate) {
  return Math.floor((dayOfYear(isoDate) - 1) / 7)
}

// 每一行是一年
const years = [...new Set(weekCalendar.map((week) => week.week_start.slice(0, 4)))]

// 月份刻度的位置：用 2010 年来算（各年份之间最多差一列，不影响看图）
function monthTickColumn(month) {
  const isoDate = `2010-${String(month).padStart(2, '0')}-01`
  return weekColumn(isoDate)
}

// 周历：106 个小格子，一格一周。颜色表示这一周属于哪一类（预热期、可分析、停业、首末周），
// 格子中间的白点表示营业天数少。用 CSS 网格排列：第 1 列放年份，后面 53 列放各周。
export function WeekCalendar() {
  const text = useText()
  const timeline = text.timeline

  return (
    <div className="calendar-scroll">
      <div className="calendar-grid" role="img" aria-label={timeline.calendarAriaLabel}>
        {MONTH_TICKS.map((month) => (
          <span
            key={month}
            className="calendar-month"
            style={{ gridColumn: monthTickColumn(month) + 2, gridRow: 1 }}
          >
            {timeline.monthTick(month)}
          </span>
        ))}
        {years.map((year, yearIndex) => (
          <Fragment key={year}>
            <span className="calendar-year" style={{ gridColumn: 1, gridRow: yearIndex + 2 }}>
              {year}
            </span>
            {weekCalendar
              .filter((week) => week.week_start.startsWith(year))
              .map((week) => {
                const category = weekCategory(week)
                const className = week.is_partial_week
                  ? `week-cell is-${category} is-partial`
                  : `week-cell is-${category}`

                return (
                  <span
                    key={week.week_start}
                    className={className}
                    style={{ gridColumn: weekColumn(week.week_start) + 2, gridRow: yearIndex + 2 }}
                    title={timeline.weekCellTitle(
                      week,
                      timeline.weekCategoryNames[category],
                      week.is_partial_week,
                    )}
                  />
                )
              })}
          </Fragment>
        ))}
      </div>
    </div>
  )
}
