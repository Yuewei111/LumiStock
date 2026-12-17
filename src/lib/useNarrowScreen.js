import { useEffect, useState } from 'react'

// 和 styles.css 里手机版样式用同一个宽度
const NARROW_QUERY = '(max-width: 640px)'

// 现在是不是窄屏（手机）。窗口宽度变化时会自动更新。
// 图表用它决定横轴放多少个刻度，避免手机上刻度文字挤在一起。
export function useNarrowScreen() {
  const [isNarrow, setIsNarrow] = useState(() => window.matchMedia(NARROW_QUERY).matches)

  useEffect(() => {
    const mediaQuery = window.matchMedia(NARROW_QUERY)

    function handleChange(event) {
      setIsNarrow(event.matches)
    }

    mediaQuery.addEventListener('change', handleChange)
    return () => {
      mediaQuery.removeEventListener('change', handleChange)
    }
  }, [])

  return isNarrow
}
