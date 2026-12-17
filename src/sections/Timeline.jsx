import { DataTable } from '../components/DataTable.jsx'
import { Disclosure, DisclosureGroup, SqlDisclosure } from '../components/Disclosure.jsx'
import { Figure } from '../components/Figure.jsx'
import { Legend } from '../components/Legend.jsx'
import { Section } from '../components/Section.jsx'
import { WeekCalendar } from '../charts/WeekCalendar.jsx'
import { sampleSelection, sqlFiles, weekCalendar, weekCategory } from '../lib/data.js'
import { formatInteger, formatPercent } from '../lib/format.js'
import { useText } from '../content/index.js'
import { ProductExplorer } from './ProductExplorer.jsx'

// 需要单独说明的周：首末周、停业周、营业天数少的周
const specialWeeks = weekCalendar.filter(
  (week) => week.is_edge_week || week.is_store_closed || week.is_partial_week,
)

// 时间轴与样本：周历、样本筛选、商品需求浏览器
export function Timeline() {
  const text = useText()
  const timeline = text.timeline

  const calendarLegendItems = [
    { key: 'usable', swatchClass: 'week-swatch is-usable', label: timeline.calendarLegend.usable },
    { key: 'warmup', swatchClass: 'week-swatch is-warmup', label: timeline.calendarLegend.warmup },
    { key: 'closed', swatchClass: 'week-swatch is-closed', label: timeline.calendarLegend.closed },
    { key: 'edge', swatchClass: 'week-swatch is-edge', label: timeline.calendarLegend.edge },
    {
      key: 'partial',
      swatchClass: 'week-swatch is-usable is-partial',
      label: timeline.calendarLegend.partial,
    },
  ]

  const specialWeekColumns = [
    {
      key: 'week',
      label: timeline.specialWeeksColumns.week,
      render: (week) => week.week_start,
    },
    {
      key: 'days',
      label: timeline.specialWeeksColumns.days,
      numeric: true,
      render: (week) => week.n_trading_days,
    },
    {
      key: 'category',
      label: timeline.specialWeeksColumns.category,
      render: (week) => {
        const categoryName = timeline.weekCategoryNames[weekCategory(week)]
        return week.is_partial_week ? `${categoryName}${timeline.partialSuffix}` : categoryName
      },
    },
  ]

  const sampleColumns = [
    {
      key: 'sample',
      label: timeline.sampleTableColumns.sample,
      render: (row) => timeline.sampleNames[row.sample_name],
    },
    {
      key: 'rule',
      label: timeline.sampleTableColumns.rule,
      render: (row) => timeline.sampleRule(row),
    },
    {
      key: 'included',
      label: timeline.sampleTableColumns.included,
      numeric: true,
      render: (row) => formatInteger(row.n_products_included),
    },
    {
      key: 'excluded',
      label: timeline.sampleTableColumns.excluded,
      numeric: true,
      render: (row) => formatInteger(row.n_products_excluded),
    },
    {
      key: 'noSales',
      label: timeline.sampleTableColumns.noSales,
      numeric: true,
      render: (row) => formatInteger(row.n_excluded_no_post_warmup_sales),
    },
    {
      key: 'excludedShare',
      label: timeline.sampleTableColumns.excludedShare,
      numeric: true,
      render: (row) => formatPercent(row.pct_post_warmup_quantity_excluded),
    },
  ]

  return (
    <Section id="timeline" title={timeline.heading}>
      <div className="prose">{timeline.intro}</div>

      <Figure
        title={timeline.calendarTitle}
        subtitle={timeline.calendarSubtitle}
        legend={<Legend items={calendarLegendItems} />}
        notes={timeline.calendarNotes}
      >
        <WeekCalendar />
      </Figure>
      <DisclosureGroup>
        <Disclosure label={text.common.viewTable} detail={timeline.specialWeeksTitle}>
          <DataTable
            columns={specialWeekColumns}
            rows={specialWeeks}
            getRowKey={(week) => week.week_start}
          />
        </Disclosure>
      </DisclosureGroup>

      <Figure
        title={timeline.sampleTitle}
        subtitle={timeline.sampleSubtitle}
        notes={timeline.sampleNotes}
      >
        <DataTable
          columns={sampleColumns}
          rows={sampleSelection}
          getRowKey={(row) => row.sample_name}
        />
      </Figure>

      <h3 className="story-heading">{timeline.explorerHeading}</h3>
      <div className="prose">{timeline.explorerIntro}</div>
      <ProductExplorer />

      <DisclosureGroup>
        <Disclosure label={text.common.methodNote}>{timeline.method}</Disclosure>
        <SqlDisclosure file={sqlFiles.calendar} />
      </DisclosureGroup>
    </Section>
  )
}
