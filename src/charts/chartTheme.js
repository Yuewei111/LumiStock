// 几张 Recharts 图共用的样式和小工具，保证坐标轴、网格线在每张图里都一样。

import { INK_MUTED, RULE, RULE_STRONG } from '../lib/colors.js'

// 坐标轴文字：小号、次要颜色
export const AXIS_TICK = { fill: INK_MUTED, fontSize: 12 }

// 横轴的轴线
export const AXIS_LINE = { stroke: RULE_STRONG }

// 网格线：只画横线，用很浅的实线
export const GRID_STROKE = RULE

// 图四周留的空白（像素）
export const CHART_MARGIN = { top: 16, right: 12, bottom: 0, left: 0 }

// 这一周是不是某个季度（1、4、7、10 月）的第一周：用来决定横轴刻度放在哪里
export function isQuarterStartWeek(isoDate) {
  const month = Number(isoDate.slice(5, 7))
  const day = Number(isoDate.slice(8, 10))
  return [1, 4, 7, 10].includes(month) && day <= 7
}

// 手机屏幕太窄，放不下每季度一个刻度，改成半年一个（1 月和 7 月）
export function isHalfYearStartWeek(isoDate) {
  const month = Number(isoDate.slice(5, 7))
  const day = Number(isoDate.slice(8, 10))
  return [1, 7].includes(month) && day <= 7
}

// 横轴刻度文字：1 月写年份，其他季度写月份
export function formatQuarterTick(isoDate) {
  const year = isoDate.slice(0, 4)
  const month = Number(isoDate.slice(5, 7))
  if (month === 1) {
    return `${year}年`
  }
  return `${month}月`
}
