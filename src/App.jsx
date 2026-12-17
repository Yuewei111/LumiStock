import { CSS_COLOR_VARIABLES } from './lib/colors.js'
import { Basket } from './sections/Basket.jsx'
import { Cleaning } from './sections/Cleaning.jsx'
import { Customers } from './sections/Customers.jsx'
import { Masthead } from './sections/Masthead.jsx'
import { NextSteps } from './sections/NextSteps.jsx'
import { Opening } from './sections/Opening.jsx'
import { Retention } from './sections/Retention.jsx'
import { SiteFooter } from './sections/SiteFooter.jsx'
import { Timeline } from './sections/Timeline.jsx'

// 整个网站只有一页，从上到下讲研究故事：
// 问题 → 数据清洗 → 谁在买 → 回头客 → 一起买 → 时间轴与样本 → 还没做完的部分
export default function App() {
  return (
    <div className="page" style={CSS_COLOR_VARIABLES}>
      <Masthead />
      <main>
        <Opening />
        <Cleaning />
        <Customers />
        <Retention />
        <Basket />
        <Timeline />
        <NextSteps />
      </main>
      <SiteFooter />
    </div>
  )
}
