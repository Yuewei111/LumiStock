// 页面上的一个板块：上面一条细线，一个标题，下面是正文、图和说明。
// id 用来做页内跳转（页眉的目录链接到 #id）。
export function Section({ id, title, children }) {
  const headingId = `${id}-heading`

  return (
    <section id={id} className="section" aria-labelledby={headingId}>
      <div className="section-inner">
        <h2 id={headingId} className="section-heading">
          {title}
        </h2>
        {children}
      </div>
    </section>
  )
}
