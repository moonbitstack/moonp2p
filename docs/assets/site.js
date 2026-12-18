/* moonp2p docs runtime: theme states, B&W mode, i18n, display dialog,
   overlay scrollbar, taskbar clock, guards. Loaded synchronously in <head>. */
(function(){
  "use strict";
  var root = document.documentElement;
  var KEY = { theme: "moonp2p.theme", tz: "moonp2p.tz", mono: "moonp2p.mono", lang: "moonp2p.lang" };
  var MODES = ["system", "light", "dark", "scheduled"];

  function store(key, val){
    try { if (val === null) sessionStorage.removeItem(key); else sessionStorage.setItem(key, val); } catch (e) {}
  }
  function read(key){
    try { return sessionStorage.getItem(key); } catch (e) { return null; }
  }
  function systemTheme(){
    return (window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches) ? "dark" : "light";
  }
  function defaultTz(){
    try { return Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC"; } catch (e) { return "UTC"; }
  }
  function validTz(tz){
    if (!tz) return false;
    try { new Intl.DateTimeFormat("en-US", { timeZone: tz }).format(new Date()); return true; } catch (e) { return false; }
  }
  function readState(){
    var theme = read(KEY.theme);
    if (MODES.indexOf(theme) < 0) theme = "system";
    var tz = read(KEY.tz);
    if (!validTz(tz)) tz = defaultTz();
    var mono = read(KEY.mono) === "1";
    var lang = read(KEY.lang);
    if (lang !== "zh" && lang !== "en"){
      var first = (navigator.languages && navigator.languages[0]) || navigator.language || "en";
      lang = /^zh/i.test(first) ? "zh" : "en";
    }
    return { theme: theme, tz: tz, mono: mono, lang: lang };
  }
  var state = readState();

  function hourIn(tz){
    try {
      var h = new Intl.DateTimeFormat("en-GB", { timeZone: tz, hour12: false, hour: "2-digit" }).format(new Date());
      return parseInt(h, 10);
    } catch (e) { return new Date().getHours(); }
  }
  function effectiveTheme(){
    if (state.theme === "system") return systemTheme();
    if (state.theme === "light") return "light";
    if (state.theme === "dark") return "dark";
    var h = hourIn(state.tz);
    return (h >= 7 && h < 19) ? "light" : "dark";
  }
  function clockText(tz){
    try {
      return new Intl.DateTimeFormat("en-GB", { timeZone: tz, hour: "2-digit", minute: "2-digit", hour12: false }).format(new Date());
    } catch (e) { return "--:--"; }
  }

  var I18N_ZH = {
    "nav.overview": "总览", "nav.guide": "指南", "nav.api": "API", "nav.playground": "演示台", "nav.github": "GitHub",
    "brand.sub": "网络邻居",
    "ctrl.display": "显示", "ctrl.bw": "黑白", "ctrl.lang": "EN",
    "mode.system": "AUTO", "mode.light": "DAY", "mode.dark": "CRT", "mode.scheduled": "SCHED",
    "disp.title": "显示属性", "disp.appearance": "外观", "disp.system": "跟随系统",
    "disp.systemHint": "系统深色时切到 CRT", "disp.light": "白天（浅色）", "disp.lightHint": "米色面板 · 青绿桌面",
    "disp.dark": "CRT（深色）", "disp.darkHint": "夜间机房 · 磷光终端", "disp.scheduled": "定时 07:00–19:00",
    "disp.scheduledHint": "按下方时区判断昼夜", "disp.mono": "黑白模式（1-bit）", "disp.monoHint": "纯黑白双色 · 老电脑单色屏",
    "disp.tz": "IANA 时区", "disp.tzHint": "定时模式与任务栏时钟都按它计算，默认读取浏览器时区。",
    "disp.now": "当前", "disp.close": "关闭", "disp.invalidTz": "时区无效，已保留原时区",
    "foot.note": "moonp2p · Apache-2.0 · moonbitstack/moonp2p",
    "tray.link": "已连接",

    "idx.kickerA": "MoonBit 点对点协议栈", "idx.kickerB": "01-P2P-MESH",
    "idx.h1a": "联机。", "idx.h1b": "传文件。", "idx.h1c": "不需要互联网。",
    "idx.lede": "moonp2p 是给 MoonBit 用的点对点网络栈。把 <b>PeerId</b> 和 <b>Multiaddr</b> 摆到桌面上，开一条加密的 Yamux 管道，同步 Swarm 状态，用 Kademlia 查邻居，用 GossipSub 广播——屋里不需要服务器。",
    "idx.cta1": "启动局域网", "idx.cta2": "打开 AUTOEXEC",
    "idx.sys.packages": "个包", "idx.sys.items": "个公开条目", "idx.sys.protocols": "种 Multiaddr 协议", "idx.sys.laws": "条形式化定律",
    "idx.hub.head": "MOONP2P HUB-08",
    "idx.crt.stickerA": "局域网聚会", "idx.crt.stickerB": "2B 机房", "idx.crt.send": "发送数据包",
    "idx.hero.status1": "就绪", "idx.hero.status2": "5 个邻居在线 · 0 条上联 · 10BASE-T", "idx.hero.status3": "NUM",
    "box.kicker": "软盘盒", "box.kickerTail": "个包",
    "box.titleA": "盒子里", "box.titleB": "都有什么。",
    "box.lede": "七张 3.5 寸软盘，一摞。按需拷走，或者从母盘把整套都跑起来——四个目标后端全部支持。",
    "box.id": "PeerId、Ed25519 身份与 Multiaddr 编解码。",
    "box.mux": "Yamux 帧编解码与 Noise XX 加密会话。",
    "box.swarm": "连接管理、多传输调度与 CRDT 地址簿同步。",
    "box.kad": "Kademlia XOR 距离、路由表与记录存取。",
    "box.pubsub": "GossipSub v1.1 主题网格、消息去重与转发。",
    "box.laws": "五条形式化定律，供 moon prove 证明。",
    "box.root": "统一入口：一条 seed 起整套点对点栈。",
    "box.install.kicker": "安装说明",
    "box.install.h": "插上电源.",
    "box.install.p": "新建一个 MoonBit 模块，把整套库加进来，然后在 moon.pkg 里按需导入子包。",
    "box.install.li1": "<code>moon add moonbitstack/moonp2p</code> 一行装好。",
    "box.install.li2": "导入 <code>moonbitstack/moonp2p</code>，子包按需再导入。",
    "box.install.li3": "wasm、wasm-gc、js、native 四个目标全部支持。",
    "box.install.foot": "Apache-2.0 · 无需调制解调器",
    "run.kicker": "启动盘", "run.kickerB": "AUTOEXEC.BAT",
    "run.title": "一个模块，<em>启动整个房间。</em>",
    "run.p": "每个能力都在小而独立的 MoonBit 包里，形状一致：喂进 seed，吐出真实字节。这段代码派生两个邻居，并完成一次 Noise XX 握手。",
    "run.noteA": "四个目标全部支持", "run.noteB": "浏览器演示台实时编译运行",
    "egg.title": "Glyph Two — 15% 彩蛋标记",

    "guide.kicker": "递进指南", "guide.kickerB": "9 步",
    "guide.title": "从 seed 到 <em>网状网。</em>",
    "guide.lede": "八步走完整个库：先派身份，再编地址、签名、开管道、加密、同步，最后查邻居与广播。每段代码都能直接编译，每段输出都是本机实跑结果。",
    "guide.toc": "本页目录", "g.out": "实际输出",
    "g.install": "安装", "g.s1": "从 seed 到 PeerId。30 个字节的种子派生出 Ed25519 密钥对，公钥做 SHA-256 multihash（0x12 0x20 + 32 字节摘要）就是 PeerId。",
    "g.s2": "Multiaddr 是斜杠分隔的协议串。解析后可以还原成规范文本，也能编码成紧凑的二进制线上格式并解码回来。",
    "g.s3": "密钥对除了派生身份，还能签消息与验签；验签失败不抛错，返回 false。",
    "g.s4": "Yamux 帧是固定 12 字节头加负载：版本、帧类型、标志、流号、长度。编码解码往返保持一致。",
    "g.s5": "Noise XX 会话用 X25519 交换共享密钥，再以 ChaCha20-Poly1305 加密；双方各自持有一个会话，双工收发并递增 nonce。",
    "g.s6": "Swarm 负责邻居地址簿。把地址写进本地 CRDT 文档，导出相对对端状态的增量，对端应用后就能读到同步地址。",
    "g.s7": "Kademlia 用 XOR 距离衡量亲疏。路由表维护邻居，查询时按目标 id 排序返回最近的 k 个，本地还能存取记录。",
    "g.s8": "GossipSub 维护主题与网格。发布返回消息与网格目标，接收端按消息 id 去重：重复消息与未订阅主题都返回 false。",
    "g.s9": "五条形式化定律覆盖 multihash 长度、度量对称、桶边界、Yamux 头长度与网格度数，可直接由 moon prove 证明。",

    "api.kicker": "接口参考", "api.kickerB": "自动生成",
    "api.title": "每个公开条目，<em>一张索引卡。</em>",
    "api.lede": "本页由 <code>scripts/gen_api.py</code> 从各包的 <code>pkg.generated.mbti</code> 与源码文档注释生成；CI 重跑后与仓库逐字节一致。",
    "api.filter": "筛选", "api.filterPh": "按名称或签名筛选…", "api.note": "个条目",
    "api.empty": "没有匹配的条目。", "api.top": "回到顶部", "api.signature": "签名", "api.kindValue": "值", "api.kindError": "错误类型", "api.kindType": "类型与方法", "api.kindTrait": "Trait", "api.kindAlias": "类型别名",

    "pg.kicker": "演示台", "pg.kickerB": "真实编译产物",
    "pg.title": "在浏览器里，<em>真跑一遍。</em>",
    "pg.lede": "本页所有结果都来自同一份 MoonBit 源码现场编译出的 JS 引擎（<code>src/examples/browser/</code> → <code>docs/engine/moonp2p.js</code>）。没有手写替身，没有写死样例：改一个种子、换一个端口，输出就跟着变。",
    "pg.engine": "引擎在线 · 已编译", "pg.engineOff": "引擎未构建 · 请先运行 moon build --release --target js src/examples/browser",
    "pg.id.h": "身份与地址", "pg.id.sub": "PeerId · Multiaddr · 线上格式",
    "pg.id.help": "种子是 64 位十六进制（32 字节）。派生 PeerId，拼一个 Multiaddr，看看它编码成多少字节的二进制。",
    "pg.seed": "种子（hex）", "pg.derive": "派生 PeerId", "pg.preset": "地址预设",
    "pg.transport": "传输", "pg.host": "主机", "pg.port": "端口", "pg.withPeer": "带 /p2p 段", "pg.build": "解析并编码",
    "pg.parseLabel": "直接解析文本", "pg.parseBtn": "解析",
    "pg.peerId": "PeerId", "pg.multhash": "Multihash", "pg.addr": "Multiaddr", "pg.wire": "线上字节（hex）",
    "pg.kad.h": "Kademlia 路由表", "pg.kad.sub": "桶计数 · 最近邻居 · 记录",
    "pg.kad.help": "本地节点持有一张表。逐个加入邻居，engine 会算出它落在哪个桶（按与本地的 XOR 前导零位）；查询时按目标 PeerId 的距离排序。",
    "pg.kad.local": "本地种子（hex）", "pg.kad.reset": "重置表", "pg.kad.add": "加入下一个邻居", "pg.kad.target": "目标种子（hex）", "pg.kad.k": "k", "pg.kad.query": "查询最近 k 个", "pg.kad.put": "写入记录",
    "pg.kad.peer": "邻居", "pg.kad.bucket": "桶", "pg.kad.dist": "到目标的 XOR 距离", "pg.kad.rank": "最近",
    "pg.kad.empty": "表是空的，先加入邻居。", "pg.kad.recKey": "记录键", "pg.kad.recVal": "记录值",
    "pg.gs.h": "GossipSub 网格", "pg.gs.sub": "5 个节点 · 主题 blocks",
    "pg.gs.help": "五个节点订阅同一主题并按环加弦的网格互联。选一个节点发布，engine 返回它的网格目标；逐点投递，再重发一次看 receive() 去重。",
    "pg.gs.topic": "主题", "pg.gs.data": "负载", "pg.gs.publish": "发布消息", "pg.gs.dup": "重发上一条（去重）", "pg.gs.reset": "重置网格",
    "pg.gs.log": "链路日志", "pg.gs.pick": "发布节点", "pg.gs.subscribed": "已订阅",
    "pg.extra.h": "引擎里的其他部件", "pg.extra.sub": "Yamux · Noise XX · Swarm CRDT",
    "pg.yamux.h": "Yamux 帧（stream 3 · Data）", "pg.yamux.p": "把一段字符串装进 12 字节头 + 负载的帧，编码再解码验证往返。",
    "pg.yamux.payload": "负载", "pg.yamux.run": "编码并解码",
    "pg.noise.h": "Noise XX 加密会话", "pg.noise.p": "用两个 32 字节密钥各建一侧会话，加密一条消息，对端解密并比对原文。",
    "pg.noise.msg": "明文", "pg.noise.run": "握手并加密",
    "pg.swarm.h": "Swarm CRDT 同步", "pg.swarm.p": "本地写入一条邻居地址，导出增量，对端应用后读回同步地址。",
    "pg.swarm.addr": "地址", "pg.swarm.run": "导出并应用增量"
  };

  function t(key, fallback){
    if (state.lang === "zh" && Object.prototype.hasOwnProperty.call(I18N_ZH, key)) return I18N_ZH[key];
    return fallback === undefined ? key : fallback;
  }

  function applyI18n(){
    var zh = state.lang === "zh";
    root.lang = zh ? "zh" : "en";
    root.setAttribute("data-lang", state.lang);
    document.querySelectorAll("[data-i18n]").forEach(function(el){
      var key = el.getAttribute("data-i18n");
      if (!el.hasAttribute("data-en")) el.setAttribute("data-en", el.textContent);
      var en = el.getAttribute("data-en");
      var val = zh ? t(key, en) : en;
      if (el.innerHTML !== val) el.innerHTML = val;
    });
    document.querySelectorAll("[data-i18n-html]").forEach(function(el){
      var key = el.getAttribute("data-i18n-html");
      if (!el.hasAttribute("data-en-html")) el.setAttribute("data-en-html", el.innerHTML);
      el.innerHTML = zh ? t(key, el.getAttribute("data-en-html")) : el.getAttribute("data-en-html");
    });
    document.querySelectorAll("[data-i18n-ph]").forEach(function(el){
      var key = el.getAttribute("data-i18n-ph");
      if (!el.hasAttribute("data-en-ph")) el.setAttribute("data-en-ph", el.getAttribute("placeholder") || "");
      el.setAttribute("placeholder", zh ? t(key, el.getAttribute("data-en-ph")) : el.getAttribute("data-en-ph"));
    });
    document.querySelectorAll("[data-i18n-title]").forEach(function(el){
      var key = el.getAttribute("data-i18n-title");
      if (!el.hasAttribute("data-en-title")) el.setAttribute("data-en-title", el.getAttribute("title") || "");
      el.setAttribute("title", zh ? t(key, el.getAttribute("data-en-title")) : el.getAttribute("data-en-title"));
    });
  }

  var modeNames = { system: "AUTO", light: "DAY", dark: "CRT", scheduled: "SCHED" };
  function applyState(){
    var eff = effectiveTheme();
    root.setAttribute("data-theme", eff);
    root.setAttribute("data-mode", state.theme);
    root.setAttribute("data-mono", state.mono ? "on" : "off");
    var readout = document.getElementById("displayReadout");
    if (readout) readout.textContent = modeNames[state.theme] || "AUTO";
    var monoBtn = document.getElementById("monoBtn");
    if (monoBtn) monoBtn.setAttribute("aria-pressed", state.mono ? "true" : "false");
    var langBtn = document.getElementById("langBtn");
    if (langBtn) langBtn.textContent = state.lang === "zh" ? "EN" : "中文";
    var status = document.getElementById("dispStatus");
    if (status){
      status.textContent = t("disp.now", "NOW") + " " + clockText(state.tz) + " · " + state.tz + " · " + (eff === "dark" ? "CRT" : "DAY") + (state.mono ? " · B&W" : "");
    }
    document.querySelectorAll(".tray-clock").forEach(function(el){
      el.textContent = clockText(state.tz);
      el.setAttribute("title", state.tz);
    });
    var tzInput = document.getElementById("dispTz");
    if (tzInput && document.activeElement !== tzInput) tzInput.value = state.tz;
    document.querySelectorAll('input[name="themeMode"]').forEach(function(r){ r.checked = r.value === state.theme; });
    var monoCheck = document.getElementById("dispMono");
    if (monoCheck) monoCheck.checked = state.mono;
  }
  function setTheme(mode){ if (MODES.indexOf(mode) < 0) return; state.theme = mode; store(KEY.theme, mode); applyState(); }
  function setMono(on){ state.mono = !!on; store(KEY.mono, state.mono ? "1" : "0"); applyState(); }
  function setLang(lang){ if (lang !== "zh" && lang !== "en") return; state.lang = lang; store(KEY.lang, lang); applyI18n(); applyState(); }
  function setTz(tz){
    if (!validTz(tz)) return false;
    state.tz = tz; store(KEY.tz, tz); applyState(); return true;
  }

  /* apply before first paint */
  root.setAttribute("data-theme", effectiveTheme());
  root.setAttribute("data-mono", state.mono ? "on" : "off");
  root.setAttribute("data-mode", state.theme);
  root.lang = state.lang === "zh" ? "zh" : "en";
  root.setAttribute("data-lang", state.lang);

  var ready = false;
  function onReady(fn){
    if (ready) fn(); else document.addEventListener("DOMContentLoaded", fn, { once: true });
  }

  window.MoonSite = {
    t: t, state: function(){ return { theme: state.theme, tz: state.tz, mono: state.mono, lang: state.lang, effective: effectiveTheme() }; },
    setTheme: setTheme, setMono: setMono, setLang: setLang, setTz: setTz, clockText: clockText,
    validTz: validTz, hourIn: hourIn
  };

  /* system theme + scheduled tick */
  if (window.matchMedia){
    try {
      window.matchMedia("(prefers-color-scheme: dark)").addEventListener("change", function(){ if (state.theme === "system") applyState(); });
    } catch (e) {}
  }
  setInterval(function(){ if (state.theme === "scheduled") applyState(); else { document.querySelectorAll(".tray-clock").forEach(function(el){ el.textContent = clockText(state.tz); }); } }, 30000);

  onReady(function(){
    ready = true;
    applyI18n();
    applyState();

    /* overlay scrollbar element */
    var rail = document.createElement("div");
    rail.className = "scroll-rail"; rail.setAttribute("aria-hidden", "true");
    rail.innerHTML = '<span class="rail-cap up"></span><div class="rail-track"><div class="scroll-thumb"></div></div><span class="rail-cap down"></span>';
    document.body.appendChild(rail);
    var thumb = rail.querySelector(".scroll-thumb");
    function paintScroll(){
      var doc = root, max = doc.scrollHeight - window.innerHeight;
      if (max <= 0){ rail.style.display = "none"; return; }
      rail.style.display = "block";
      var cap = parseFloat(getComputedStyle(rail).getPropertyValue("--cap")) || 0;
      var trackH = window.innerHeight - 2 * cap;
      var th = Math.max(22, Math.round(trackH * (window.innerHeight / doc.scrollHeight)));
      thumb.style.height = th + "px";
      thumb.style.transform = "translateY(" + Math.round((window.scrollY / max) * (trackH - th)) + "px)";
    }
    window.addEventListener("scroll", paintScroll, { passive: true });
    window.addEventListener("resize", paintScroll);
    paintScroll();

    /* topbar controls */
    var displayBtn = document.getElementById("displayBtn");
    var dialog = document.getElementById("displayDialog");
    function openDialog(){
      if (!dialog) return;
      dialog.classList.add("open");
      var first = dialog.querySelector('input[name="themeMode"]:checked') || dialog.querySelector("[data-close-dialog]");
      if (first) first.focus();
    }
    function closeDialog(){
      if (!dialog) return;
      dialog.classList.remove("open");
      if (displayBtn) displayBtn.focus();
    }
    if (displayBtn) displayBtn.addEventListener("click", openDialog);
    if (dialog){
      dialog.addEventListener("click", function(e){ if (e.target === dialog) closeDialog(); });
      dialog.querySelectorAll("[data-close-dialog]").forEach(function(b){ b.addEventListener("click", closeDialog); });
      dialog.querySelectorAll('input[name="themeMode"]').forEach(function(r){
        r.addEventListener("change", function(){ if (r.checked) setTheme(r.value); });
      });
      var monoCheck = document.getElementById("dispMono");
      if (monoCheck) monoCheck.addEventListener("change", function(){ setMono(monoCheck.checked); });
      var tzInput = document.getElementById("dispTz");
      if (tzInput){
        tzInput.value = state.tz;
        function commitTz(){
          var v = tzInput.value.trim();
          if (!setTz(v)){
            tzInput.value = state.tz;
            tzInput.setAttribute("aria-invalid", "true");
            tzInput.title = t("disp.invalidTz", "Unknown IANA time zone");
          } else {
            tzInput.removeAttribute("aria-invalid");
            tzInput.removeAttribute("title");
          }
        }
        tzInput.addEventListener("change", commitTz);
        tzInput.addEventListener("keydown", function(e){ if (e.key === "Enter"){ e.preventDefault(); commitTz(); } });
      }
    }
    document.addEventListener("keydown", function(e){
      if (e.key === "Escape" && dialog && dialog.classList.contains("open")) closeDialog();
    });
    var monoBtn = document.getElementById("monoBtn");
    if (monoBtn) monoBtn.addEventListener("click", function(){ setMono(!state.mono); });
    var langBtn = document.getElementById("langBtn");
    if (langBtn) langBtn.addEventListener("click", function(){ setLang(state.lang === "zh" ? "en" : "zh"); });

    /* stats from scripts/gen_api.py */
    var stats = window.MOONP2P_STATS;
    if (stats){
      document.querySelectorAll("[data-stat]").forEach(function(el){
        var k = el.getAttribute("data-stat");
        if (Object.prototype.hasOwnProperty.call(stats, k)) el.textContent = String(stats[k]);
      });
    }

    /* API filter */
    var filter = document.getElementById("apiFilter");
    if (filter){
      var items = Array.prototype.slice.call(document.querySelectorAll(".api-item"));
      var counter = document.getElementById("apiCount");
      var empty = document.getElementById("apiEmpty");
      function applyFilter(){
        var q = filter.value.trim().toLowerCase();
        var shown = 0;
        items.forEach(function(it){
          var hay = (it.getAttribute("data-name") || "") + " " + (it.textContent || "");
          var hit = !q || hay.toLowerCase().indexOf(q) >= 0;
          if (hit) shown++;
          it.hidden = !hit;
        });
        if (counter) counter.textContent = shown + " / " + items.length;
        if (empty) empty.style.display = shown ? "none" : "block";
      }
      filter.addEventListener("input", applyFilter);
      applyFilter();
    }

    /* CRT easter egg: click the 15% Glyph Two mark */
    var egg = document.querySelector(".crt .egg-mark");
    if (egg){
      egg.style.pointerEvents = "auto";
      egg.style.cursor = "pointer";
      egg.addEventListener("click", function(){
        egg.classList.add("egg-flash");
        setTimeout(function(){ egg.classList.remove("egg-flash"); }, 1100);
      });
    }

    /* guards: no drag, no page-wide Ctrl+A */
    document.addEventListener("dragstart", function(e){
      if (e.target.closest && e.target.closest("img,svg,canvas,a")) e.preventDefault();
    });
    document.addEventListener("keydown", function(e){
      if ((e.ctrlKey || e.metaKey) && (e.key === "a" || e.key === "A")){
        var el = e.target;
        if (el && (el.tagName === "INPUT" || el.tagName === "TEXTAREA" || el.isContentEditable)) return;
        var pre = document.activeElement && document.activeElement.closest && document.activeElement.closest("pre");
        e.preventDefault();
        if (pre){
          var r = document.createRange(); r.selectNodeContents(pre);
          var sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(r);
        }
      }
    });
  });
})();
