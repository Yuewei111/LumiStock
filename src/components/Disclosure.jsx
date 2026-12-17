import { useText } from '../content/index.js'

// 可以展开的补充内容：查看数据表、方法说明、查看 SQL。
// 用浏览器自带的 <details> 和 <summary>：不用写展开、收起的代码，键盘和读屏软件也能直接用。
export function Disclosure({ label, detail, children }) {
  return (
    <details className="disclosure">
      <summary>
        <span className="disclosure-label">{label}</span>
        {detail ? <span className="disclosure-detail">{detail}</span> : null}
      </summary>
      <div className="disclosure-body">{children}</div>
    </details>
  )
}

// 展开后显示一个 SQL 文件的全文
export function SqlDisclosure({ file }) {
  const text = useText()

  return (
    <Disclosure label={text.common.viewSql} detail={<code>{file.fileName}</code>}>
      <pre className="code-block">
        <code>{file.source}</code>
      </pre>
    </Disclosure>
  )
}

// 一组说明块放在一起，上下用细线隔开
export function DisclosureGroup({ children }) {
  return <div className="disclosure-group">{children}</div>
}
