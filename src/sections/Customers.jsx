import { useState } from 'react'
import { DataTable } from '../components/DataTable.jsx'
import { Disclosure, DisclosureGroup, SqlDisclosure } from '../components/Disclosure.jsx'
import { Figure } from '../components/Figure.jsx'
import { SegmentLegend } from '../components/Legend.jsx'
import { Section } from '../components/Section.jsx'
import { SegmentedControl } from '../components/SegmentedControl.jsx'
import { SegmentShareBar } from '../charts/SegmentShareBar.jsx'
import { ThresholdChart } from '../charts/ThresholdChart.jsx'
import { WeeklySegmentsChart } from '../charts/WeeklySegmentsChart.jsx'
import { SEGMENT_ORDER } from '../lib/colors.js'
import { shareBySegment, sqlFiles, thresholdSensitivity, weeklySegments } from '../lib/data.js'
import { formatInteger, formatPercent } from '../lib/format.js'
import { useText } from '../content/index.js'

const THRESHOLD_SEGMENTS = ['high_frequency', 'repeat', 'new']

// 周序列的数据表：首末两周不画，也不放进表里
const weeklyTableRows = weeklySegments.filter((week) => !week.is_edge_week)

// 谁在买：每周的客户构成、预热期后的总构成、高频门槛的稳健性检验
export function Customers() {
  const text = useText()
  const customers = text.customers
  const [mode, setMode] = useState('units')

  // 按固定顺序（高频、复购、新客、无编号）排好的占比
  const orderedShares = Object.fromEntries(
    SEGMENT_ORDER.map((segment) => [segment, shareBySegment[segment]]),
  )
  const shareLegendValues = Object.fromEntries(
    SEGMENT_ORDER.map((segment) => [segment, formatPercent(shareBySegment[segment])]),
  )

  // 周序列表格：每类客户一列，停业周写"停业"
  const weeklyColumns = [
    {
      key: 'week',
      label: text.timeline.specialWeeksColumns.week,
      render: (week) => week.week_start,
    },
    ...SEGMENT_ORDER.map((segment) => ({
      key: segment,
      label: text.segments.shortNames[segment],
      numeric: true,
      render: (week) => (week.is_store_closed ? '—' : formatInteger(week[segment])),
    })),
  ]

  const thresholdColumns = [
    {
      key: 'threshold',
      label: customers.thresholdTableColumns.threshold,
      render: (row) => customers.thresholdLabel(row.threshold),
    },
    {
      key: 'high',
      label: customers.thresholdTableColumns.high,
      numeric: true,
      render: (row) => formatPercent(row.pct_qty_high_frequency),
    },
    {
      key: 'repeat',
      label: customers.thresholdTableColumns.repeat,
      numeric: true,
      render: (row) => formatPercent(row.pct_qty_repeat),
    },
    {
      key: 'new',
      label: customers.thresholdTableColumns.new,
      numeric: true,
      render: (row) => formatPercent(row.pct_qty_new),
    },
    {
      key: 'customers',
      label: customers.thresholdTableColumns.customers,
      numeric: true,
      render: (row) => formatInteger(row.n_customers_ever_high_frequency),
    },
  ]

  const modeControl = (
    <SegmentedControl
      label={customers.modeControlLabel}
      options={customers.modeOptions}
      value={mode}
      onChange={setMode}
    />
  )

  return (
    <Section id="customers" title={customers.heading}>
      <div className="prose">{customers.intro}</div>

      <Figure
        title={customers.weeklyTitle}
        subtitle={customers.weeklySubtitles[mode]}
        controls={modeControl}
        legend={<SegmentLegend />}
        notes={customers.weeklyNotes}
      >
        <WeeklySegmentsChart mode={mode} />
      </Figure>
      <DisclosureGroup>
        <Disclosure label={text.common.viewTable}>
          <DataTable
            columns={weeklyColumns}
            rows={weeklyTableRows}
            getRowKey={(week) => week.week_start}
          />
        </Disclosure>
      </DisclosureGroup>

      <Figure
        title={customers.shareTitle}
        subtitle={customers.shareSubtitle}
        legend={<SegmentLegend values={shareLegendValues} />}
      >
        <SegmentShareBar shares={orderedShares} label={customers.shareBarLabel(orderedShares)} />
      </Figure>

      <div className="prose section-gap">{customers.thresholdIntro}</div>
      <Figure
        title={customers.thresholdTitle}
        subtitle={customers.thresholdSubtitle}
        legend={<SegmentLegend segments={THRESHOLD_SEGMENTS} />}
        notes={customers.thresholdNotes}
      >
        <ThresholdChart />
      </Figure>
      <DisclosureGroup>
        <Disclosure label={text.common.viewTable}>
          <DataTable
            columns={thresholdColumns}
            rows={thresholdSensitivity}
            getRowKey={(row) => row.threshold}
          />
        </Disclosure>
      </DisclosureGroup>

      <aside className="callout">
        <h3 className="callout-heading">{customers.caveatHeading}</h3>
        {customers.caveatBody}
      </aside>

      <DisclosureGroup>
        <Disclosure label={text.common.methodNote}>{customers.method}</Disclosure>
        <SqlDisclosure file={sqlFiles.customers} />
      </DisclosureGroup>
    </Section>
  )
}
