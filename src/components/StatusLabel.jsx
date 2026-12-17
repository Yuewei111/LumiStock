import { useText } from '../content/index.js'

// 进度标签：已完成 / 下一步 / 计划中。
// 除了文字，前面的小方块形状也不同（实心 / 半实心 / 空心），不只靠颜色区分。
export function StatusLabel({ status }) {
  const text = useText()

  return <span className={`status-label is-${status}`}>{text.common.status[status]}</span>
}
