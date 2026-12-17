// 全站颜色。图表（SVG）直接用这里的十六进制值；
// App.jsx 会把其中几个写成 CSS 变量，图例色块也用它们，保证颜色只有一个来源。

// 四类客户的颜色：同一类客户在每张图里都是同一个颜色。
// 顺序（高频 → 复购 → 新客 → 无客户编号）也是堆叠图从下到上的顺序。
// 这组颜色用 dataviz 的色盲校验脚本检查过：相邻两色在红绿色盲模拟下仍可区分（ΔE ≥ 8），
// 正常视力下相邻色差 ≥ 15。"无客户编号"是缺失信息，故意用不抢眼的灰色。
export const SEGMENT_COLORS = {
  high_frequency: '#2b579a',
  repeat: '#2f9470',
  new: '#e0912f',
  unknown: '#cbc8be',
}

export const SEGMENT_ORDER = ['high_frequency', 'repeat', 'new', 'unknown']

// 文字和线条
export const INK = '#1c1f1d'
export const INK_SECONDARY = '#4b514d'
export const INK_MUTED = '#616862'
export const RULE = '#d6d9d0'
export const RULE_STRONG = '#b3b7ad'
export const PAPER = '#f4f5f0'

// 语义色
export const REMOVED = '#b23a48' // 清洗时被删掉的部分
export const DEMAND = '#4b514d' // 商品的普通销量
export const WARMUP = '#c5c8be' // 周历里的预热期

// 留存热力图的顺序色阶：和高频客户同一个蓝色色相，由浅到深（按 OKLCH 亮度均匀递减）。
export const SEQUENTIAL_BLUES = [
  '#e7effc',
  '#c6d9f6',
  '#a3bfeb',
  '#7da3dd',
  '#5c87c8',
  '#406bad',
  '#2c5491',
  '#1e3f71',
]

// 留存曲线的线色：取色阶里较深的一档，和热力图呼应
export const RETENTION_LINE = SEQUENTIAL_BLUES[6]

// 写到页面根元素上的 CSS 变量
export const CSS_COLOR_VARIABLES = {
  '--seg-high-frequency': SEGMENT_COLORS.high_frequency,
  '--seg-repeat': SEGMENT_COLORS.repeat,
  '--seg-new': SEGMENT_COLORS.new,
  '--seg-unknown': SEGMENT_COLORS.unknown,
  '--removed': REMOVED,
  '--demand': DEMAND,
  '--warmup': WARMUP,
}
