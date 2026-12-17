import { Section } from '../components/Section.jsx'
import { StatusLabel } from '../components/StatusLabel.jsx'
import { useText } from '../content/index.js'

// 还没做完的部分：路线图（没有数字）和目前已知的局限
export function NextSteps() {
  const text = useText()
  const nextSteps = text.nextSteps

  return (
    <Section id="next" title={nextSteps.heading}>
      <div className="prose">{nextSteps.intro}</div>

      <ol className="roadmap">
        {nextSteps.roadmap.map((item) => (
          <li key={item.title} className="roadmap-item">
            <div>
              <h3 className="roadmap-title">{item.title}</h3>
              <p className="roadmap-body">{item.body}</p>
            </div>
            <StatusLabel status={item.status} />
          </li>
        ))}
      </ol>

      <h3 className="story-heading">{nextSteps.limitationsHeading}</h3>
      <div className="prose">
        <ul>
          {nextSteps.limitations.map((item) => (
            <li key={item}>{item}</li>
          ))}
        </ul>
      </div>
    </Section>
  )
}
