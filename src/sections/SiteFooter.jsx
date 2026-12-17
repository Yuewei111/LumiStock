import { DisclosureGroup, SqlDisclosure } from '../components/Disclosure.jsx'
import { sqlFiles } from '../lib/data.js'
import { useText } from '../content/index.js'

// 页脚：数据来源、数字是怎么来的、网站用什么搭的
export function SiteFooter() {
  const text = useText()
  const footer = text.footer

  return (
    <footer className="site-footer">
      <div className="site-footer-inner">
        <p>{footer.source}</p>
        <p>{footer.reproducibility}</p>
        <p>{footer.builtWith}</p>
        <DisclosureGroup>
          <SqlDisclosure file={sqlFiles.siteExport} />
        </DisclosureGroup>
      </div>
    </footer>
  )
}
