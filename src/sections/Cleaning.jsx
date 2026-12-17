import { useState } from 'react'
import { DataTable } from '../components/DataTable.jsx'
import { Disclosure, DisclosureGroup, SqlDisclosure } from '../components/Disclosure.jsx'
import { Figure } from '../components/Figure.jsx'
import { Section } from '../components/Section.jsx'
import { SegmentedControl } from '../components/SegmentedControl.jsx'
import { CleaningStepsChart } from '../charts/CleaningStepsChart.jsx'
import { bulkExamples, cancelledOrders, cleaningLog, sqlFiles } from '../lib/data.js'
import {
  formatDateTime,
  formatInteger,
  formatPounds,
  formatPoundsRounded,
} from '../lib/format.js'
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

// 数据清洗：每一步删了多少（可切换 行数 / 件数 / 金额），再讲三个具体的例子
export function Cleaning() {
  const text = useText()
  const cleaning = text.cleaning
  const [metric, setMetric] = useState('rows')

  const stepColumns = [
    {
      key: 'step',
      label: cleaning.stepTableColumns.step,
      numeric: true,
      render: (row) => row.step_no,
    },
    {
      key: 'action',
      label: cleaning.stepTableColumns.action,
      render: (row) => cleaning.stepLabels[row.step_no],
    },
    {
      key: 'rowsRemoved',
      label: cleaning.stepTableColumns.rowsRemoved,
      numeric: true,
      render: (row) => formatInteger(row.rows_removed),
    },
    {
      key: 'unitsRemoved',
      label: cleaning.stepTableColumns.unitsRemoved,
      numeric: true,
      render: (row) => formatInteger(row.quantity_removed),
    },
    {
      key: 'revenueRemoved',
      label: cleaning.stepTableColumns.revenueRemoved,
      numeric: true,
      render: (row) => formatPoundsRounded(row.revenue_removed),
    },
    {
      key: 'rowsAfter',
      label: cleaning.stepTableColumns.rowsAfter,
      numeric: true,
      render: (row) => formatInteger(row.rows_after),
    },
  ]

  const cancelColumns = [
    {
      key: 'product',
      label: cleaning.cancelTableColumns.product,
      render: (row) => <ProductCell code={row.stock_code} name={row.description} />,
    },
    {
      key: 'units',
      label: cleaning.cancelTableColumns.units,
      numeric: true,
      render: (row) => formatInteger(row.units),
    },
    {
      key: 'price',
      label: cleaning.cancelTableColumns.price,
      numeric: true,
      render: (row) => formatPounds(row.unit_price),
    },
    {
      key: 'orderTime',
      label: cleaning.cancelTableColumns.orderTime,
      render: (row) => formatDateTime(row.order_time),
    },
    {
      key: 'delay',
      label: cleaning.cancelTableColumns.delay,
      numeric: true,
      render: (row) => cleaning.formatDelay(row.minutes_until_cancelled),
    },
  ]

  const bulkColumns = [
    {
      key: 'date',
      label: cleaning.bulkTableColumns.date,
      render: (row) => row.order_date,
    },
    {
      key: 'product',
      label: cleaning.bulkTableColumns.product,
      render: (row) => <ProductCell code={row.stock_code} name={row.description} />,
    },
    {
      key: 'units',
      label: cleaning.bulkTableColumns.units,
      numeric: true,
      render: (row) => formatInteger(row.units),
    },
    {
      key: 'price',
      label: cleaning.bulkTableColumns.price,
      numeric: true,
      render: (row) => formatPounds(row.unit_price),
    },
    {
      key: 'medianPrice',
      label: cleaning.bulkTableColumns.medianPrice,
      numeric: true,
      render: (row) => formatPounds(row.median_price),
    },
    {
      key: 'medianWeekly',
      label: cleaning.bulkTableColumns.medianWeekly,
      numeric: true,
      render: (row) => formatInteger(row.median_weekly_units),
    },
  ]

  const metricControl = (
    <SegmentedControl
      label={cleaning.metricControlLabel}
      options={cleaning.metricOptions}
      value={metric}
      onChange={setMetric}
    />
  )

  return (
    <Section id="cleaning" title={cleaning.heading}>
      <div className="prose">{cleaning.intro}</div>

      <Figure
        title={cleaning.metricTitles[metric]}
        subtitle={cleaning.metricSubtitles[metric]}
        controls={metricControl}
        notes={cleaning.chartNotes}
      >
        <CleaningStepsChart metric={metric} />
      </Figure>
      <DisclosureGroup>
        <Disclosure label={text.common.viewTable}>
          <DataTable columns={stepColumns} rows={cleaningLog} getRowKey={(row) => row.step_no} />
        </Disclosure>
      </DisclosureGroup>

      <h3 className="story-heading">{cleaning.overlapHeading}</h3>
      <div className="prose">{cleaning.overlapBody}</div>

      <h3 className="story-heading">{cleaning.cancelHeading}</h3>
      <div className="prose">{cleaning.cancelBody}</div>
      <Figure title={cleaning.cancelTableTitle} subtitle={cleaning.cancelTableSubtitle}>
        <DataTable
          columns={cancelColumns}
          rows={cancelledOrders}
          getRowKey={(row) => `${row.cancel_invoice}-${row.stock_code}`}
        />
      </Figure>

      <h3 className="story-heading">{cleaning.bulkHeading}</h3>
      <div className="prose">{cleaning.bulkBody}</div>
      <Figure title={cleaning.bulkTableTitle} subtitle={cleaning.bulkTableSubtitle}>
        <DataTable
          columns={bulkColumns}
          rows={bulkExamples}
          getRowKey={(row) => `${row.stock_code}-${row.order_date}-${row.units}`}
        />
      </Figure>

      <DisclosureGroup>
        <Disclosure label={text.common.methodNote}>{cleaning.method}</Disclosure>
        <SqlDisclosure file={sqlFiles.clean} />
      </DisclosureGroup>
    </Section>
  )
}
