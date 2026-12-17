import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// 纯静态网站：数据来自 outputs/ 下导出的 JSON，SQL 原文来自 sql/，打包时一起放进页面。
// base: './' 让打包后的文件用相对路径，放在任意子路径下都能打开（例如 GitHub Pages 的 /LumiStock/）。
export default defineConfig({
  plugins: [react()],
  base: './',
})
