import { DataTable } from '../components/DataTable.jsx'
import { Disclosure, DisclosureGroup, SqlDisclosure } from '../components/Disclosure.jsx'
import { Figure } from '../components/Figure.jsx'
import { Section } from '../components/Section.jsx'
import { RetentionCurveChart } from '../charts/RetentionCurveChart.jsx'
import { RetentionHeatmap } from '../charts/RetentionHeatmap.jsx'
import { retentionCurve, sqlFiles } from '../lib/data.js'
import { formatInteger, formatPercent } from '../lib/format.js'
import { useText } from '../content/index.js'

// 回头客：加权平均留存曲线 + 每个同期群的留存热力图
export function Retention() {
  const text = useText()
  const retention = text.retention

  const curveColumns = [
    {
      key: 'month',
      label: retention.curveTableColumns.month,
      numeric: true,
      render: (row) => row.months_since_first,
    },
    {
      key: 'cohorts',
      label: retention.curveTableColumns.cohorts,
      numeric: true,
      render: (row) => row.n_cohorts,
    },
    {
      key: 'customers',
      label: retention.curveTableColumns.customers,
      numeric: true,
      render: (row) => formatInteger(row.n_customers),
    },
    {
      key: 'retention',
      label: retention.curveTableColumns.retention,
      numeric: true,
      render: (row) => formatPercent(row.weighted_retention_pct),
    },
  ]

  return (
    <Section id="retention" title={retention.heading}>
      <div className="prose">{retention.intro}</div>

      <Figure
        title={retention.curveTitle}
        subtitle={retention.curveSubtitle}
        notes={retention.curveNotes}
      >
        <RetentionCurveChart />
      </Figure>
      <DisclosureGroup>
        <Disclosure label={text.common.viewTable}>
          <DataTable
            columns={curveColumns}
            rows={retentionCurve}
            getRowKey={(row) => row.months_since_first}
          />
        </Disclosure>
      </DisclosureGroup>

      <Figure
        title={retention.heatmapTitle}
        subtitle={retention.heatmapSubtitle}
        notes={retention.heatmapNotes}
      >
        <RetentionHeatmap />
      </Figure>

      <DisclosureGroup>
        <Disclosure label={text.common.methodNote}>{retention.method}</Disclosure>
        <SqlDisclosure file={sqlFiles.retention} />
      </DisclosureGroup>
    </Section>
  )
}
