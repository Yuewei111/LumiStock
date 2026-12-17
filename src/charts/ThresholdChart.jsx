import { thresholdSensitivity } from '../lib/data.js'
import { useText } from '../content/index.js'
import { SegmentShareBar } from './SegmentShareBar.jsx'

// 这张图只看有客户编号的销量，所以只有三类
const THRESHOLD_SEGMENTS = ['high_frequency', 'repeat', 'new']

// 三个高频门槛各画一根 100% 横条，比较三类客户的销量占比怎么随门槛变化
export function ThresholdChart() {
  const text = useText()

  return (
    <div className="threshold-rows">
      {thresholdSensitivity.map((row) => {
        const shares = {
          high_frequency: row.pct_qty_high_frequency,
          repeat: row.pct_qty_repeat,
          new: row.pct_qty_new,
        }

        return (
          <div key={row.threshold} className="threshold-row">
            <div className="threshold-label">
              <span>{text.customers.thresholdLabel(row.threshold)}</span>
              {row.is_main_threshold ? (
                <span className="tag">{text.customers.mainThresholdTag}</span>
              ) : null}
            </div>
            <SegmentShareBar
              shares={shares}
              segments={THRESHOLD_SEGMENTS}
              label={text.customers.shareBarLabel(shares)}
            />
            <div className="threshold-value">{text.customers.thresholdValue(row)}</div>
          </div>
        )
      })}
    </div>
  )
}
