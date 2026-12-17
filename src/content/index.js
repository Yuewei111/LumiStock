import { zh } from './zh.jsx'

// 网页上的文字。目前只有中文版；
// 以后加英文版（en.jsx，结构和 zh.jsx 完全一样）时，在这里按当前语言返回 zh 或 en，
// 各个组件都不用改。
export function useText() {
  return zh
}
