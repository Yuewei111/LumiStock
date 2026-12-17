import { SEGMENT_COLORS, SEGMENT_ORDER } from '../lib/colors.js'
import { useText } from '../content/index.js'

// 图例：色块 + 名称，可以再跟一个数值。
// 色块只用来表示"是哪一类"；文字一律用正文颜色，不用数据颜色。
export function Legend({ items }) {
  return (
    <ul className="legend">
      {items.map((item) => (
        <li key={item.key} className="legend-item">
          <span
            className={item.swatchClass ? `legend-swatch ${item.swatchClass}` : 'legend-swatch'}
            style={item.color ? { background: item.color } : undefined}
            aria-hidden="true"
          />
          <span className="legend-label">{item.label}</span>
          {item.value ? <span className="legend-value">{item.value}</span> : null}
        </li>
      ))}
    </ul>
  )
}

// 四类客户的图例。values 可选：{ repeat: '44.62%', ... }
export function SegmentLegend({ segments = SEGMENT_ORDER, values }) {
  const text = useText()

  const items = segments.map((segment) => ({
    key: segment,
    color: SEGMENT_COLORS[segment],
    label: text.segments.shortNames[segment],
    value: values ? values[segment] : null,
  }))

  return <Legend items={items} />
}
