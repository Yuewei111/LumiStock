import { useText } from '../content/index.js'

// 页眉：左边是项目名，右边是页内目录（点一下跳到对应板块）
export function Masthead() {
  const text = useText()
  const masthead = text.masthead

  return (
    <header className="masthead">
      <div className="masthead-inner">
        <p className="masthead-title">
          <a className="wordmark" href="#question">
            {masthead.wordmark}
          </a>
          <span className="masthead-descriptor">{masthead.descriptor}</span>
        </p>
        <nav className="site-nav" aria-label={masthead.navLabel}>
          <ul>
            {masthead.nav.map((item) => (
              <li key={item.id}>
                <a href={`#${item.id}`}>{item.label}</a>
              </li>
            ))}
          </ul>
        </nav>
      </div>
    </header>
  )
}
