import { StatusLabel } from '../components/StatusLabel.jsx'
import { useText } from '../content/index.js'

// 开头：研究问题、一段说明、研究链条（做到哪一步了）、数据清单
export function Opening() {
  const text = useText()
  const opening = text.opening

  return (
    <section id="question" className="section section-opening" aria-labelledby="question-heading">
      <div className="section-inner">
        <h1 id="question-heading" className="page-title">
          {opening.title}
        </h1>
        <p className="standfirst">{opening.standfirst}</p>
        <p className="progress-note">{opening.progress}</p>

        <div className="opening-grid">
          <div>
            <h2 className="minor-heading">{opening.chainHeading}</h2>
            <ol className="chain">
              {opening.chain.map((step) => (
                <li key={step.name} className="chain-step">
                  <span className="chain-name">{step.name}</span>
                  <span className="chain-detail">{step.detail}</span>
                  <StatusLabel status={step.status} />
                </li>
              ))}
            </ol>
          </div>

          <div>
            <h2 className="minor-heading">{opening.docketHeading}</h2>
            <dl className="docket">
              {opening.docket.map((row) => (
                <div key={row.label} className="docket-row">
                  <dt>{row.label}</dt>
                  <dd>{row.value}</dd>
                </div>
              ))}
            </dl>
          </div>
        </div>
      </div>
    </section>
  )
}
