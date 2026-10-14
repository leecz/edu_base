---

# 📚 Reading & Learning Interface UI/UX Specification

## 1. 核心设计原则 (Design Principles)
* **Text-First & Distraction-Free**：文字与内容是第一优先级，无关控件在阅读时自动退隐。
* **Eye-Comfort Contrast**：杜绝 `#000000` 与 `#FFFFFF` 纯色硬碰，使用柔和对比。
* **Strict Measure Control**：严格限制正文单行最大字符数（中文 35~42 字，英文 60~75 字符）。
* **Frictionless Learning**：选中即操作，划线、释义、笔记操作路径最短化。

---

## 2. Design Tokens (样式变量定义)

### 2.1 色彩系统 (Themes)
系统必须支持三种预设主题，且支持系统级暗色自动切换。

```json
{
  "themes": {
    "light": {
      "bg-primary": "#FBFBFB",
      "bg-surface": "#FFFFFF",
      "text-primary": "#242424",
      "text-secondary": "#6B6B6B",
      "text-muted": "#8F8F8F",
      "border": "#E5E5E5",
      "accent": "#2B6CB0",
      "highlight-yellow": "rgba(254, 240, 138, 0.6)",
      "highlight-green": "rgba(187, 247, 208, 0.6)"
    },
    "sepia": { // 护眼羊皮纸模式
      "bg-primary": "#F7F1E5",
      "bg-surface": "#EFE6D5",
      "text-primary": "#3E362C",
      "text-secondary": "#6A5F52",
      "text-muted": "#9A8C7A",
      "border": "#E4D8C3",
      "accent": "#8A5A2B",
      "highlight-yellow": "rgba(234, 179, 8, 0.35)",
      "highlight-green": "rgba(74, 222, 128, 0.35)"
    },
    "dark": { // 柔和深色模式
      "bg-primary": "#141414",
      "bg-surface": "#1F1F1F",
      "text-primary": "#D6D6D6",
      "text-secondary": "#8C8C8C",
      "text-muted": "#5C5C5C",
      "border": "#2E2E2E",
      "accent": "#63B3ED",
      "highlight-yellow": "rgba(250, 204, 21, 0.3)",
      "highlight-green": "rgba(34, 197, 94, 0.3)"
    }
  }
}
```

### 2.2 排版字阶 (Typography Tokens)
| Token | Web / Desktop | Mobile (< 768px) | Line Height | Letter Spacing | 用途 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `font-title-h1` | 32px (2rem) | 26px (1.625rem) | 1.3 | -0.02em | 文章标题 |
| `font-title-h2` | 24px (1.5rem) | 20px (1.25rem) | 1.4 | -0.01em | 章节主标题 |
| `font-title-h3` | 18px (1.125rem) | 17px (1.06rem) | 1.5 | 0 | 小节标题 |
| `font-body-base`| 18px (1.125rem) | 16px (1rem) | **1.75** | 0.01em (中文0.02em) | **正文默认** |
| `font-body-sm`  | 14px (0.875rem) | 13px (0.812rem) | 1.6 | 0 | 引用/注释/辅助 |
| `font-caption`  | 12px (0.75rem) | 12px (0.75rem) | 1.4 | 0 | 进度/时间/微角标 |

* **Font-Family 规范**：
  * **中文首选**：`system-ui, -apple-system, "PingFang SC", "Noto Sans SC", "Source Han Sans CN", sans-serif`
  * **衬线阅读模式（可选）**：`"Source Han Serif CN", "Songti SC", Georgia, serif`

---

## 3. 响应式布局规格 (Responsive Layout)

### 3.1 容器与网格
* **Desktop (≥ 1024px)**:
  * 采用 **3 栏或 2 栏非对称居中**。
  * **Left (可选)**: 目录/大纲树 (固定宽 240px，轻量静默显示)。
  * **Center (主阅读区)**: `max-width: 680px ~ 720px` 严格锁定居中，左右留白由 `margin: auto` 填充。
  * **Right (可选)**: 笔记流或批注栏 (宽度 240px，超出视窗时折叠为抽屉)。
* **Tablet (768px - 1023px)**:
  * 单栏居中，`max-width: 680px`，两侧页边距 `px-8 (32px)`。
  * 大纲与笔记收起至滑出抽屉 (Slide-over Drawer)。
* **Mobile (< 768px)**:
  * 单栏全屏流式，左右 Padding：`px-5 (20px)`。
  * 绝对禁用水平横向滚动条（图片等超宽内容自适应 `max-width: 100%`）。

---

## 4. 核心组件规格 (Component Specifications)

### 4.1 顶部全局阅读进度条 (Reading Progress Bar)
* **表现**：固定置顶于屏幕最顶部（`fixed top-0 left-0 w-full z-50`）。
* **尺寸**：高度 `2px` 或 `3px`，不占位。
* **背景/前景色**：透明背景，前景色为 `theme.accent`。
* **计算逻辑**：`Current_Scroll_Y / (Article_Total_Height - Window_Height) * 100%`。

### 4.2 沉浸式导航栏 (Immersive Header & Navigation)
* **Desktop 端**：
  * 常驻极简 Header（包含：面包屑返回、字号切换 `A- / A+`、主题切换、大纲开关）。
* **Mobile 端**：
  * **滚动隐藏策略**：
    * 当页面向下滑动（Scroll Down > 10px）时：顶部 Header 与底部控制栏 `transform: translateY` 平滑滑出屏幕（Duration 200ms）。
    * 当页面向上微滑（Scroll Up > 5px）或**单击屏幕正文中央区域（Tap Center）**时：控件以 `translateY(0)` 平滑滑回。

### 4.3 划线与批注浮层 (Selection Action Popover)
* **触发机制**：监听用户的文本划选（Web 监听 `mouseup` / `selectionchange`，Mobile 监听文本高亮操作）。
* **位置计算**：基于选取范围的虚拟元素坐标（`Selection.getRangeAt(0).getBoundingClientRect()`），居中悬浮在选取文字上方 `8px` 处。
* **功能按键组**：
  1. `Highlight`（黄/绿/下划线）
  2. `Note`（写批注/想法）
  3. `Copy`（复制纯文本/带出处引用）
  4. `AI Explain`（调用 AI 释义/总结当前选段）
* **移动端适配**：如果浮层超出屏幕顶部，则翻转展示在所选文字下方，防止被顶栏遮挡。

### 4.4 学习型信息块 (Learning Blocks)
* **Callout (概念/重点卡片)**：
  * 带有左侧 `3px` 强调色竖线，背景比 `bg-primary` 稍亮/稍深一级。
  * 内置图标（Tip / Info / Warning）。
* **Toggle List (折叠记忆块)**：
  * 用于自我测验（Self-testing）与长论证收拢。
  * 点击标题平滑展开内容，带有顺滑高度动画（Accordion 动效）。

### 4.5 术语释义弹窗 (Glossary / Footnote Popover)
* **触发**：正文中的专有名词（带浅点虚线下划线）或引用角标 `[1]`。
* **Web 端**：Hover 悬停延时 150ms 触发 Popover；
* **Mobile 端**：点击触发底部拉起轻量 ActionSheet / 半屏弹窗，避免跳离正文阅读流。

---

## 5. 状态管理与交互规格 (State Management)

### 5.1 本地偏好持久化状态 (`reader-settings-store`)
必须保存在 `localStorage`，重新进入页面时无缝恢复：
```typescript
interface ReaderSettings {
  theme: 'light' | 'sepia' | 'dark' | 'system';
  fontSizeRatio: number; // 默认 1.0 (基准16/18px)，范围 0.85 - 1.3
  fontFamily: 'sans' | 'serif';
  lineSpacing: 'comfortable' | 'spacious'; // 对应 1.6 vs 1.8
  isZenMode: boolean; // 是否全屏隐藏边栏/杂项
}
```

### 5.2 进度与位置记忆
* 离开页面时记录阅读进度（或记录当前最近的段落锚点 ID：`current-block-id`）。
* 再次加载时，平滑定位（`scrollIntoView({ behavior: 'smooth' })`）到上次离开的位置，并提示“已恢复到上次阅读位置”。

---

## 6. 前端代码实现基线 (AI 编码指令参考 - Tailwind CSS)

开发时请严格遵循以下规则输出代码：

1. **主排版容器约束**：
   ```html
   <main class="w-full min-h-screen bg-[var(--bg-primary)] text-[var(--text-primary)] transition-colors duration-200">
     <article class="mx-auto px-5 md:px-8 max-w-[680px] text-[1.125rem] leading-[1.75] font-sans antialiased break-words">
       <!-- Content here -->
     </article>
   </main>
   ```

2. **标题与段落间距规则**：
   * 段落底部间距：`p { margin-bottom: 1.5em; }`
   * H2 标题上方间距：`h2 { margin-top: 2.25em; margin-bottom: 0.75em; }`
   * 必须配置 `hyphens: auto; text-wrap: pretty;` 改善中文与英文段尾孤字（Widows）排版。

3. **滚动性能**：
   * 监听滚动时必须做节流（Throttle）或使用 `IntersectionObserver` 监测章节阅读进度，禁止在 `window.onscroll` 中运行重计算逻辑。