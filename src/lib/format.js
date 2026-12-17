// 数字和日期的显示格式。网页上所有数字都经过这里，保证写法一致。

const integerFormatter = new Intl.NumberFormat('zh-CN', { maximumFractionDigits: 0 })
const compactFormatter = new Intl.NumberFormat('zh-CN', {
  notation: 'compact',
  maximumFractionDigits: 1,
})

// 排版用的减号"−"，比连字符"-"更清楚
const MINUS = '−'

function withSign(value, text) {
  if (value < 0) {
    return `${MINUS}${text}`
  }
  return text
}

// 1067371 → "1,067,371"；-476819 → "−476,819"
export function formatInteger(value) {
  const text = integerFormatter.format(Math.abs(Math.round(value)))
  return withSign(value, text)
}

// 坐标轴刻度用的简写：150000 → "15万"
export function formatCompact(value) {
  if (Math.abs(value) < 10000) {
    return formatInteger(value)
  }
  return withSign(value, compactFormatter.format(Math.abs(value)))
}

// 小数原样显示，最多保留两位：45.8 → "45.8"，44.68 → "44.68"
const decimalFormatter = new Intl.NumberFormat('zh-CN', { maximumFractionDigits: 2 })

export function formatDecimal(value) {
  return withSign(value, decimalFormatter.format(Math.abs(value)))
}

// 固定小数位数，表格里同一列的小数点能对齐：45.8 → "45.80"
export function formatFixed(value, digits = 2) {
  return withSign(value, Math.abs(value).toFixed(digits))
}

// 传进来的已经是百分数（44.62 表示 44.62%），这里只决定保留几位小数。
// 默认两位，和 SQL 输出、论文里的写法一致。
export function formatPercent(value, digits = 2) {
  return `${Number(value).toFixed(digits)}%`
}

// 0 到 1 之间的比例 → 百分数：0.8174 → "81.7%"
export function formatRatioAsPercent(value, digits = 1) {
  return formatPercent(value * 100, digits)
}

// 英镑，保留两位小数：2.08 → "£2.08"
export function formatPounds(value) {
  return withSign(value, `£${Math.abs(value).toFixed(2)}`)
}

// 英镑，取整：19249474.08 → "£19,249,474"
export function formatPoundsRounded(value) {
  const text = integerFormatter.format(Math.abs(Math.round(value)))
  return withSign(value, `£${text}`)
}

// "2010-05-31" → "2010 年 5 月 31 日"
export function formatDateLong(isoDate) {
  const [year, month, day] = isoDate.slice(0, 10).split('-').map(Number)
  return `${year} 年 ${month} 月 ${day} 日`
}

// "2010-03-01" → "2010 年 3 月"
export function formatMonthLabel(isoDate) {
  const [year, month] = isoDate.slice(0, 7).split('-').map(Number)
  return `${year} 年 ${month} 月`
}

// "2011-12-09 09:15:00" → "2011-12-09 09:15"
export function formatDateTime(isoDateTime) {
  return isoDateTime.slice(0, 16)
}

// 分钟数 → "12 分钟" 或 "22 小时 4 分钟"
export function formatDuration(minutes) {
  if (minutes < 60) {
    return `${minutes} 分钟`
  }
  const hours = Math.floor(minutes / 60)
  const restMinutes = minutes % 60
  if (restMinutes === 0) {
    return `${hours} 小时`
  }
  return `${hours} 小时 ${restMinutes} 分钟`
}

// "2010-05-31" → 时间戳（毫秒，按 UTC 算，避免时区让日期错一天）
export function toTimestamp(isoDate) {
  return Date.parse(`${isoDate.slice(0, 10)}T00:00:00Z`)
}

// 时间戳 → "2010-05-31"
export function timestampToIsoDate(timestamp) {
  return new Date(timestamp).toISOString().slice(0, 10)
}
