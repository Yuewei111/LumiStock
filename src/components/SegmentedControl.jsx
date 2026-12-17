// 一组互斥的按钮，用来切换图的口径（例如 行数 / 件数 / 金额）。
// aria-pressed 告诉读屏软件哪一个按钮是当前选中的。
export function SegmentedControl({ label, options, value, onChange }) {
  return (
    <div className="segmented" role="group" aria-label={label}>
      {options.map((option) => (
        <button
          key={option.value}
          type="button"
          aria-pressed={option.value === value}
          onClick={() => onChange(option.value)}
        >
          {option.label}
        </button>
      ))}
    </div>
  )
}
