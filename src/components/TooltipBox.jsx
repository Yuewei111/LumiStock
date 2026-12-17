// 鼠标悬停在图上时显示的小框（给 Recharts 的 Tooltip 用）。
// rows：[{ key, label, value, color（可选，显示一个小色块） }]
export function TooltipBox({ title, rows, note }) {
  return (
    <div className="chart-tooltip">
      <p className="chart-tooltip-title">{title}</p>
      {rows.length > 0 ? (
        <dl>
          {rows.map((row) => (
            <div key={row.key} className="chart-tooltip-row">
              <dt>
                {row.color ? (
                  <span className="legend-swatch" style={{ background: row.color }} aria-hidden="true" />
                ) : null}
                {row.label}
              </dt>
              <dd>{row.value}</dd>
            </div>
          ))}
        </dl>
      ) : null}
      {note ? <p className="chart-tooltip-note">{note}</p> : null}
    </div>
  )
}
