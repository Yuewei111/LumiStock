import { DataTable } from '../components/DataTable.jsx'
import { Disclosure, DisclosureGroup, SqlDisclosure } from '../components/Disclosure.jsx'
import { Figure } from '../components/Figure.jsx'
import { Section } from '../components/Section.jsx'
import { basketTopPairs, sqlFiles } from '../lib/data.js'
import { formatFixed, formatInteger, formatRatioAsPercent } from '../lib/format.js'
import { useText } from '../content/index.js'

// 商品编码 + 商品名，表格里用
function ProductCell({ code, name }) {
  return (
    <span className="product-cell">
      <code>{code}</code>
      <span className="product-name">{name}</span>
    </span>
  )
}

// 一起买：关联最强的商品组合
export function Basket() {
  const text = useText()
  const basket = text.basket

  const columns = [
    {
      key: 'productA',
      label: basket.tableColumns.productA,
      render: (row) => <ProductCell code={row.code_a} name={row.name_a} />,
    },
    {
      key: 'productB',
      label: basket.tableColumns.productB,
      render: (row) => <ProductCell code={row.code_b} name={row.name_b} />,
    },
    {
      key: 'together',
      label: basket.tableColumns.together,
      numeric: true,
      render: (row) => formatInteger(row.n_together),
    },
    {
      key: 'lift',
      label: basket.tableColumns.lift,
      numeric: true,
      render: (row) => formatFixed(row.lift, 2),
    },
    {
      key: 'confidenceAB',
      label: basket.tableColumns.confidenceAB,
      numeric: true,
      render: (row) => formatRatioAsPercent(row.confidence_a_to_b),
    },
    {
      key: 'confidenceBA',
      label: basket.tableColumns.confidenceBA,
      numeric: true,
      render: (row) => formatRatioAsPercent(row.confidence_b_to_a),
    },
  ]

  return (
    <Section id="basket" title={basket.heading}>
      <div className="prose">{basket.intro}</div>

      <Figure title={basket.tableTitle} subtitle={basket.tableSubtitle} notes={basket.notes}>
        <DataTable
          columns={columns}
          rows={basketTopPairs}
          getRowKey={(row) => `${row.code_a}-${row.code_b}`}
        />
      </Figure>

      <DisclosureGroup>
        <Disclosure label={text.common.methodNote}>{basket.method}</Disclosure>
        <SqlDisclosure file={sqlFiles.basket} />
      </DisclosureGroup>
    </Section>
  )
}
