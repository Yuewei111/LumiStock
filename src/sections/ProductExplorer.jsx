import { useState } from 'react'
import { Figure } from '../components/Figure.jsx'
import { Legend } from '../components/Legend.jsx'
import { ProductDemandChart } from '../charts/ProductDemandChart.jsx'
import { DEMAND } from '../lib/colors.js'
import { explorerProducts } from '../lib/data.js'
import { useText } from '../content/index.js'

// 下拉菜单里三组商品的先后顺序
const REASON_ORDER = ['top_volume', 'bulk_orders', 'zero_fill_example']

// 商品需求浏览器：选一件商品，看它每周的销量
export function ProductExplorer() {
  const text = useText()
  const timeline = text.timeline
  const [stockCode, setStockCode] = useState(explorerProducts[0].stock_code)

  const product = explorerProducts.find((item) => item.stock_code === stockCode)
  const reasonNote = timeline.explorerReasonNotes[product.reason]

  const legendItems = [
    { key: 'regular', color: DEMAND, label: timeline.explorerLegend.regular },
    { key: 'bulk', swatchClass: 'is-hatched', label: timeline.explorerLegend.bulk },
  ]

  const productSelect = (
    <label className="select-control">
      <span>{timeline.explorerSelectLabel}</span>
      <select value={stockCode} onChange={(event) => setStockCode(event.target.value)}>
        {REASON_ORDER.map((reason) => (
          <optgroup key={reason} label={timeline.explorerReasonGroups[reason]}>
            {explorerProducts
              .filter((item) => item.reason === reason)
              .map((item) => (
                <option key={item.stock_code} value={item.stock_code}>
                  {item.stock_code} · {item.description}
                </option>
              ))}
          </optgroup>
        ))}
      </select>
    </label>
  )

  const notes = (
    <>
      {reasonNote ? <p>{reasonNote(product)}</p> : null}
      {timeline.explorerNotes}
    </>
  )

  return (
    <Figure
      title={timeline.explorerTitle(product)}
      subtitle={timeline.explorerSubtitle}
      controls={productSelect}
      legend={<Legend items={legendItems} />}
      notes={notes}
    >
      <p className="explorer-summary">{timeline.explorerSummary(product)}</p>
      <ProductDemandChart product={product} />
    </Figure>
  )
}
