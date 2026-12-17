// 图（或表）的外框：
//   上面是一句结论式标题、单位说明，右边可以放切换按钮；
//   中间是图本身；下面是注释。
export function Figure({ title, subtitle, controls, legend, notes, children }) {
  return (
    <figure className="figure">
      <div className="figure-header">
        <div className="figure-heading">
          <h3 className="figure-title">{title}</h3>
          {subtitle ? <p className="figure-subtitle">{subtitle}</p> : null}
        </div>
        {controls ? <div className="figure-controls">{controls}</div> : null}
      </div>
      {legend ? <div className="figure-legend">{legend}</div> : null}
      <div className="figure-body">{children}</div>
      {notes ? <figcaption className="figure-notes">{notes}</figcaption> : null}
    </figure>
  )
}
