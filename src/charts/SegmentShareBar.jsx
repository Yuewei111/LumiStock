import { SEGMENT_COLORS, SEGMENT_ORDER } from '../lib/colors.js'

// 一根 100% 的横条：每一段的长度 = 这一类客户的销量占比。
// 用 CSS 的 flex-grow 按比例分配宽度；段与段之间留 2px 空隙，方便分清边界。
// label 是给读屏软件的文字说明（图本身对它们不可见）。
export function SegmentShareBar({ shares, segments = SEGMENT_ORDER, label }) {
  return (
    <div className="share-bar" role="img" aria-label={label}>
      {segments.map((segment) => (
        <span
          key={segment}
          className="share-bar-segment"
          style={{ flexGrow: shares[segment], background: SEGMENT_COLORS[segment] }}
        />
      ))}
    </div>
  )
}
