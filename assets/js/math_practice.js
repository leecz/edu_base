/* 融会贯通 · 练习/通关 hook
 *
 * 客户端出题（qgen 参数化 8 题/轮，或静态题库抽样），点击选项即判对错并展示解析；
 * 每次作答 pushEvent("answer") 落库，全部答完 pushEvent("finish")；
 * 通关模式等待服务端 gate_result 事件决定横幅内容。
 * DOM 由本 hook 全权管理（容器带 phx-update="ignore"）。
 */
const ROUND_SIZE = 8;

const shuffle = (a) => {
  a = a.slice();
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
};

const esc = (s) =>
  String(s == null ? "" : s)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");

// 判断题识别：仅 2 个选项且语义为「对/错」（与原项目一致）
function isJudge(q) {
  if (!q.opts || q.opts.length !== 2) return false;
  const s = q.opts.map((x) => String(x).trim());
  const yes = s.some((x) => x === "对" || x === "正确" || x === "✓" || x === "✔");
  const no = s.some((x) => x === "错" || x === "错误" || x === "✗" || x === "✘");
  return yes && no;
}

function judgeMark(text) {
  const t = String(text).trim();
  return t === "对" || t === "正确" || t === "✓" || t === "✔" ? "✓" : "✗";
}

function shuffleOptions(q) {
  const idx = shuffle(q.opts.map((_, i) => i));
  return { opts: idx.map((i) => q.opts[i]), ans: idx.indexOf(q.ans) };
}

function renderFigOf(q) {
  if (!q || !q.fig || !window.Fig) return "";
  let name, params = {};
  if (typeof q.fig === "string") name = q.fig;
  else { name = q.fig.name; params = q.fig; }
  if (!window.Fig[name]) return "";
  try { return `<div class="mq-fig">${window.Fig[name](params)}</div>`; }
  catch (e) { return ""; }
}

const OPT_BASE = "mq-opt";

const MathPractice = {
  mounted() {
    this.techCode = this.el.dataset.tech;
    this.mode = this.el.dataset.mode;
    this.tech = (window.TECHNIQUES || []).find((t) => t.id === this.techCode);

    // 不在前端打包数据里的技巧（数据库新增/管理端创建）：用服务端随页面下发的题库
    if (!this.tech && this.el.dataset.questions) {
      try {
        this.tech = { id: this.techCode, questions: JSON.parse(this.el.dataset.questions) };
      } catch (e) {
        this.tech = null;
      }
    }

    if (!this.tech) {
      this.el.innerHTML = `<div class="rounded-xl bg-base-200/60 p-6 text-sm text-base-content/60">题目数据未加载，请刷新重试。</div>`;
      return;
    }

    this.handleEvent("gate_result", (payload) => this.showGateResult(payload));
    this.startRound();
  },

  startRound() {
    this.questions = this.buildRound();
    this.answered = 0;
    this.correct = 0;
    this.el.innerHTML = "";

    const list = document.createElement("div");
    list.className = "space-y-5";
    this.el.appendChild(list);
    this.list = list;

    this.questions.forEach((q, i) => list.appendChild(this.renderQuestion(q, i)));

    const bar = document.createElement("div");
    bar.className = "mt-6 flex flex-wrap items-center gap-3";
    bar.innerHTML = `
      <button type="button" class="btn btn-ghost btn-sm" data-action="again">🔄 再练一组</button>
      <span class="text-sm text-base-content/50" data-progress>已答 0/${this.questions.length}</span>`;
    this.el.appendChild(bar);
    bar.querySelector('[data-action="again"]').addEventListener("click", () => this.startRound());
    this.progress = bar.querySelector("[data-progress]");
  },

  buildRound() {
    const t = this.tech;

    if (typeof t.qgen === "function") {
      return t.qgen(ROUND_SIZE);
    }

    const all = t.questions || [];
    const idx = shuffle(all.map((_, i) => i));
    const count =
      this.mode === "gate" ? all.length : Math.min(all.length, Math.max(5, Math.ceil(all.length * 0.7)));
    return idx.slice(0, count).map((i) => all[i]);
  },

  renderQuestion(q, qi) {
    const judge = isJudge(q);
    const disp = judge ? { opts: q.opts, ans: q.ans } : shuffleOptions(q);
    const startAt = Date.now();

    const card = document.createElement("div");
    card.className = "mq-card";

    const levelTag =
      q.level === "易错"
        ? '<span class="mq-tag warn">易错</span>'
        : q.level === "进阶"
          ? '<span class="mq-tag hard">进阶</span>'
          : '<span class="mq-tag">基础</span>';

    card.innerHTML = `
      <div class="flex items-start gap-2">
        <span class="mt-0.5 shrink-0 text-sm font-bold text-[#9ca3af]">${qi + 1}.</span>
        <p class="font-semibold leading-relaxed text-[#1f2937]">${esc(q.q)}${levelTag}</p>
      </div>
      ${renderFigOf(q)}
      <div class="mq-opts ${judge ? "judge" : ""}"></div>
      <div class="explain hidden"></div>`;

    const optsBox = card.querySelector(".mq-opts");
    disp.opts.forEach((optText, i) => {
      const opt = document.createElement("button");
      opt.type = "button";
      opt.className = judge ? "mq-opt judge" : OPT_BASE;
      opt.innerHTML = `<span class="mq-mark ${judge ? "judge" : ""}">${judge ? judgeMark(optText) : String.fromCharCode(65 + i)}</span><span>${esc(optText)}</span>`;
      opt.addEventListener("click", () =>
        this.answer(card, opt, optsBox, q, disp, i, optText, Date.now() - startAt)
      );
      optsBox.appendChild(opt);
    });

    return card;
  },

  answer(card, opt, optsBox, q, disp, chosen, chosenText, durationMs) {
    if (card.dataset.done === "1") return;
    card.dataset.done = "1";

    const correct = chosen === disp.ans;
    Array.from(optsBox.children).forEach((o, i) => {
      o.style.pointerEvents = "none";
      if (i === disp.ans) o.classList.add("is-correct");
    });
    if (!correct) opt.classList.add("is-wrong");

    const ex = card.querySelector(".explain");
    ex.className = "explain mq-explain";
    ex.innerHTML = `<p>${esc(q.explain || "")}</p>${
      q.point ? `<p class="mt-2" style="color: var(--math-warn)">🎯 要点：${esc(q.point)}</p>` : ""
    }`;

    this.pushEvent("answer", {
      correct: correct,
      question: q.q,
      chosen: chosenText,
      answer: disp.opts[disp.ans],
      level: q.level || "基础",
      point: q.point || "",
      duration_ms: durationMs,
    });

    this.answered++;
    if (correct) this.correct++;
    this.progress.textContent = `已答 ${this.answered}/${this.questions.length} · 答对 ${this.correct}`;

    if (this.answered === this.questions.length) this.finish();
  },

  finish() {
    const total = this.questions.length;
    this.pushEvent("finish", { correct: this.correct, total: total });

    if (this.mode !== "gate") {
      this.banner(`
        <div class="text-lg font-semibold">本轮完成 ${total} 题，答对 ${this.correct} 题。</div>
        <div class="mt-1 text-sm text-base-content/60">做错的题已记入薄弱点，连对 2 轮可消除。</div>`);
    }
    // 通关模式：等待服务端 gate_result 事件再出横幅
  },

  showGateResult(payload) {
    if (payload.pass) {
      this.banner(`
        <div class="text-lg font-semibold text-success">🎉 融会贯通！本技巧已掌握</div>
        ${
          payload.next_code
            ? `<div class="mt-1 text-sm text-base-content/60">下一技巧已解锁：<b>${esc(payload.next_name)}</b></div>
               <a class="btn btn-primary btn-sm mt-3" href="/math/${payload.next_code}">去学习 ${esc(payload.next_name)}</a>`
            : `<div class="mt-1 text-sm text-base-content/60">已通关，去路径页挑选下一个技巧继续吧。</div>`
        }
        <a class="btn btn-ghost btn-sm mt-3 ml-2" href="/math">返回路径</a>`);
    } else {
      this.banner(`
        <div class="text-lg font-semibold text-warning">还差一点：本次答对 ${this.correct}/${this.questions.length}${
          payload.weak_remaining ? `，还有 ${payload.weak_remaining} 个薄弱点没清零` : ""
        }</div>
        <div class="mt-1 text-sm text-base-content/60">再练几组清零薄弱点后再来通关。</div>
        <button type="button" class="btn btn-primary btn-sm mt-3" data-action="again">🔄 再练一组</button>`);
      this.el.querySelector('[data-action="again"]')?.addEventListener("click", () => this.startRound());
    }
  },

  banner(html) {
    const div = document.createElement("div");
    div.className = "mt-6 rounded-2xl border border-base-300 bg-base-100 p-6 text-center";
    div.innerHTML = html;
    this.el.appendChild(div);
    div.scrollIntoView({ behavior: "smooth", block: "center" });
  },
};

export default MathPractice;
