// 侧栏导航的当前项高亮：按 location.pathname 匹配 href，
// 给命中的 .nav-item 加 .nav-item-active（浅色强调底 + 强调文字）。
const NavActive = {
  mounted() {
    const path = window.location.pathname

    this.el.querySelectorAll("a[href].nav-item").forEach((a) => {
      const href = a.getAttribute("href")
      const active =
        href === "/" ? path === "/" : path === href || path.startsWith(href + "/")

      if (active) a.classList.add("nav-item-active")
    })
  }
}

export default NavActive
