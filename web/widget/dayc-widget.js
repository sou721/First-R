// Variables used by Scriptable.
// These must be at the very top of the file. Do not edit.
// icon-color: blue; icon-glyph: chart-pie;

// まるっと一日 ウィジェット（Scriptable 用） v1.0.0
//
// 同期用の非公開リポジトリ（data.json）を読み、今日の円グラフと、今・次の予定を表示します。
//  - ホーム画面：小・中・大
//  - ロック画面：円形・長方形・1行
// 使い方は https://sou721.github.io/First-R/widget/ を見てください。
//
// トークンは iPhone のキーチェーンにだけ保存します。このファイルやほかの場所には書きません。
// 電波がないときは、前回読み込んだ予定（トークンは含まない）を表示します。

const CONFIG = {
  repo: 'sou721/dayc-data', // ウィジェットの「Parameter」に別のリポジトリ名を入れると、そちらを読みます
  appUrl: 'https://sou721.github.io/First-R/', // ウィジェットをタップしたときに開く
  tokenKey: 'dayc_sync_token', // キーチェーンの保存名
  cacheFile: 'dayc-widget-cache.json',
};

const WEEK = ['日', '月', '火', '水', '木', '金', '土'];
const MINUTES_PER_DAY = 1440;

// ------------------------------------------------------------------ データ（画面に依存しない処理）

function pad2(n) {
  return String(n).padStart(2, '0');
}

/** 端末の日付 → yyyy-MM-dd */
function dateKey(d) {
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
}

/** 0時からの分 → H:MM */
function formatHM(m) {
  const h = Math.floor(m / 60);
  return `${h}:${pad2(m % 60)}`;
}

function minuteOfDay(d) {
  return d.getHours() * 60 + d.getMinutes() + d.getSeconds() / 60;
}

/** data.json の中身から、削除されていない予定を取り出す。形式が違えば例外。 */
function parseSyncText(text) {
  const t = (text || '').trim();
  if (!t) return { events: [] };
  const j = JSON.parse(t);
  if (!j || j.format !== 'dayc-sync') throw new Error('format');
  if (typeof j.version !== 'number' || j.version > 1) throw new Error('version');
  const raw = (j.collections && j.collections.events) || {};
  const events = [];
  for (const id of Object.keys(raw)) {
    const r = raw[id];
    if (!r || r.x || !r.d) continue; // 削除済み
    const d = r.d;
    const start = Number(d.startMinute);
    const end = Number(d.endMinute);
    if (typeof d.date !== 'string' || !(start >= 0) || !(end > start) || end > MINUTES_PER_DAY) continue;
    events.push({
      id: String(d.id || id),
      date: d.date,
      title: String(d.title || ''),
      color: /^#[0-9a-fA-F]{6}$/.test(d.colorHex || '') ? d.colorHex : '#4A90E2',
      start,
      end,
    });
  }
  return { events };
}

/** その日の予定（開始順） */
function eventsOn(events, key) {
  return events.filter((e) => e.date === key).sort((a, b) => a.start - b.start || a.end - b.end);
}

/** 今の予定と、これからの予定 */
function currentAndUpcoming(dayEvents, nowMin) {
  const current = dayEvents.find((e) => e.start <= nowMin && nowMin < e.end) || null;
  const upcoming = dayEvents.filter((e) => e.start > nowMin);
  return { current, upcoming };
}

/** 次にウィジェットを描き直す時刻：次の予定の始まり・終わり（なければ15分後、早くても5分後） */
function nextRefresh(dayEvents, now) {
  const nowMin = minuteOfDay(now);
  const base = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  let next = nowMin + 15;
  for (const e of dayEvents) {
    for (const m of [e.start, e.end]) {
      if (m > nowMin && m < next) next = m;
    }
  }
  next = Math.max(next, nowMin + 5);
  // 日付が変わったら描き直す
  next = Math.min(next, MINUTES_PER_DAY + 0.5);
  return new Date(base.getTime() + next * 60000);
}

/** 角度（ラジアン）：0時が真上、時計回り */
function minuteToAngle(m) {
  return (m / MINUTES_PER_DAY) * 2 * Math.PI - Math.PI / 2;
}

/** ドーナツ形の扇の輪郭（外側の弧 → 内側の弧を逆向き） */
function ringSectorPoints(cx, cy, rOuter, rInner, start, end) {
  const a0 = minuteToAngle(start);
  const a1 = minuteToAngle(end);
  const steps = Math.max(2, Math.ceil(((a1 - a0) / (2 * Math.PI)) * 240));
  const pts = [];
  for (let i = 0; i <= steps; i++) {
    const a = a0 + ((a1 - a0) * i) / steps;
    pts.push([cx + Math.cos(a) * rOuter, cy + Math.sin(a) * rOuter]);
  }
  for (let i = steps; i >= 0; i--) {
    const a = a0 + ((a1 - a0) * i) / steps;
    pts.push([cx + Math.cos(a) * rInner, cy + Math.sin(a) * rInner]);
  }
  return pts;
}

function dateLabel(d) {
  return `${d.getMonth() + 1}月${d.getDate()}日(${WEEK[d.getDay()]})`;
}

const ERROR_TEXT = {
  noToken: 'Scriptable でこのスクリプトを開き、トークンを設定してください',
  badToken: 'トークンが正しくないか、期限が切れています',
  notFound: 'リポジトリか data.json が見つかりません',
  forbidden: 'トークンにこのリポジトリを読む権限がありません',
  badData: 'data.json を読み取れませんでした',
  network: '接続できませんでした',
  http: 'GitHub でエラーが起きました',
};

function errorOfStatus(status) {
  if (status === 401) return 'badToken';
  if (status === 403 || status === 429) return 'forbidden';
  if (status === 404) return 'notFound';
  return 'http';
}

// ------------------------------------------------------------------ 読み込み（Scriptable の機能を使う）

function repoName() {
  const p = (typeof args !== 'undefined' && args.widgetParameter) || '';
  return /^[A-Za-z0-9-]+\/[A-Za-z0-9._-]+$/.test(p.trim()) ? p.trim() : CONFIG.repo;
}

function cachePath() {
  const fm = FileManager.local();
  return fm.joinPath(fm.documentsDirectory(), CONFIG.cacheFile);
}

function readCache() {
  try {
    const fm = FileManager.local();
    const p = cachePath();
    if (!fm.fileExists(p)) return null;
    const j = JSON.parse(fm.readString(p));
    if (j.repo !== repoName()) return null;
    return { data: parseSyncText(j.text), savedAt: new Date(j.savedAt) };
  } catch (_) {
    return null;
  }
}

function writeCache(text) {
  try {
    // 予定だけを保存する（トークンは入れない）
    FileManager.local().writeString(cachePath(), JSON.stringify({ repo: repoName(), savedAt: Date.now(), text }));
  } catch (_) {
    // 保存できなくても表示は続ける
  }
}

function getToken() {
  return Keychain.contains(CONFIG.tokenKey) ? Keychain.get(CONFIG.tokenKey) : '';
}

/** data.json を読む。失敗したら前回の内容と、失敗の種類を返す（エラーの中身は出さない）。 */
async function loadData() {
  const token = getToken();
  if (!token) return { error: 'noToken', cache: readCache() };
  try {
    const req = new Request(`https://api.github.com/repos/${repoName()}/contents/data.json?t=${Date.now()}`);
    req.headers = {
      Authorization: `Bearer ${token}`,
      Accept: 'application/vnd.github.raw+json',
      'X-GitHub-Api-Version': '2022-11-28',
    };
    req.timeoutInterval = 15;
    const text = await req.loadString();
    const status = req.response && req.response.statusCode;
    if (status !== 200) return { error: errorOfStatus(status), status, cache: readCache() };
    let data;
    try {
      data = parseSyncText(text);
    } catch (_) {
      return { error: 'badData', cache: readCache() };
    }
    writeCache(text);
    return { data };
  } catch (_) {
    return { error: 'network', cache: readCache() };
  }
}

// ------------------------------------------------------------------ 描画

const GRAY = '#8E8E93';
const HAND = '#FF3B30';

/** 今日の円グラフ（背景は透明なので、明るい画面でも暗い画面でも使える） */
function drawChart(dayEvents, nowMin, size, opts = {}) {
  const labels = opts.labels !== false && size >= 110;
  const ctx = new DrawContext();
  ctx.size = new Size(size, size);
  ctx.opaque = false;
  ctx.respectScreenScale = true;

  const c = size / 2;
  const rOuter = c - (labels ? 10 : 1);
  const rInner = rOuter * (opts.innerRatio || 0.5);

  const fillPoly = (pts, color, alpha = 1) => {
    const path = new Path();
    path.addLines(pts.map(([x, y]) => new Point(x, y)));
    path.closeSubpath();
    ctx.addPath(path);
    ctx.setFillColor(new Color(color, alpha));
    ctx.fillPath();
  };

  // 予定のない時間帯（薄いグレー）
  fillPoly(ringSectorPoints(c, c, rOuter, rInner, 0, MINUTES_PER_DAY), GRAY, 0.22);

  // 予定（境目が分かるよう少しすき間を空ける）
  const gap = Math.min(2, 360 / size) * (MINUTES_PER_DAY / 360) * 0.5;
  for (const e of dayEvents) {
    const s = e.start + (e.start === 0 && e.end === MINUTES_PER_DAY ? 0 : gap);
    const t = e.end - (e.start === 0 && e.end === MINUTES_PER_DAY ? 0 : gap);
    if (t <= s) continue;
    fillPoly(ringSectorPoints(c, c, rOuter, rInner, s, t), e.color);
  }

  // 0・6・12・18時
  if (labels) {
    ctx.setFont(Font.semiboldSystemFont(8));
    ctx.setTextColor(new Color(GRAY));
    ctx.setTextAlignedCenter();
    for (const h of [0, 6, 12, 18]) {
      const a = minuteToAngle(h * 60);
      const x = c + Math.cos(a) * (rOuter + 6);
      const y = c + Math.sin(a) * (rOuter + 6);
      ctx.drawTextInRect(String(h), new Rect(x - 8, y - 5.5, 16, 11));
    }
  }

  // 今の時刻（赤い針）
  if (nowMin != null) {
    const a = minuteToAngle(nowMin);
    const path = new Path();
    path.move(new Point(c + Math.cos(a) * (rInner - 2), c + Math.sin(a) * (rInner - 2)));
    path.addLine(new Point(c + Math.cos(a) * (rOuter + 1), c + Math.sin(a) * (rOuter + 1)));
    ctx.addPath(path);
    ctx.setStrokeColor(new Color(opts.handColor || HAND));
    ctx.setLineWidth(Math.max(1.5, size / 70));
    ctx.strokePath();
    const dot = Math.max(3, size / 30);
    ctx.setFillColor(new Color(opts.handColor || HAND));
    ctx.fillEllipse(
      new Rect(c + Math.cos(a) * (rOuter + 1) - dot / 2, c + Math.sin(a) * (rOuter + 1) - dot / 2, dot, dot),
    );
  }
  return ctx.getImage();
}

const FG = () => Color.dynamic(new Color('#1C1C1E'), new Color('#F2F2F7'));
const SUB = () => Color.dynamic(new Color('#6C6C70'), new Color('#AEAEB2'));
const BG = () => Color.dynamic(new Color('#FFFFFF'), new Color('#1C1C1E'));

function addText(stack, text, font, color, lines = 1) {
  const t = stack.addText(text);
  t.font = font;
  t.textColor = color || FG();
  t.lineLimit = lines;
  t.minimumScaleFactor = 0.7;
  return t;
}

/** 予定1行：色の点・時刻・予定名 */
function addEventRow(stack, e, opts = {}) {
  const row = stack.addStack();
  row.layoutHorizontally();
  row.centerAlignContent();
  row.spacing = 5;
  const dot = row.addStack();
  dot.size = new Size(8, 8);
  dot.cornerRadius = 4;
  dot.backgroundColor = new Color(e.color);
  const time = addText(row, opts.now ? '今' : formatHM(e.start), Font.mediumMonospacedSystemFont(opts.size || 12), opts.now ? new Color(HAND) : SUB());
  time.lineLimit = 1;
  addText(row, e.title, opts.now ? Font.boldSystemFont(opts.size || 12) : Font.systemFont(opts.size || 12));
  row.addSpacer();
  return row;
}

function addEventList(stack, dayEvents, nowMin, max, size) {
  const { current, upcoming } = currentAndUpcoming(dayEvents, nowMin);
  const list = [];
  if (current) list.push([current, true]);
  for (const e of upcoming) list.push([e, false]);
  if (list.length === 0) {
    addText(stack, dayEvents.length ? 'このあとの予定はありません' : '今日の予定はありません', Font.systemFont(size), SUB(), 2);
    return;
  }
  for (const [e, now] of list.slice(0, max)) addEventRow(stack, e, { now, size });
  if (list.length > max) addText(stack, `ほか${list.length - max}件`, Font.systemFont(size - 2), SUB());
}

function addFooter(stack, result) {
  if (!result.error) return;
  const when = result.cache ? `${formatHM(Math.floor(minuteOfDay(result.cache.savedAt)))}時点` : '';
  addText(stack, `⚠︎ ${when ? when + '・' : ''}${ERROR_TEXT[result.error]}`, Font.systemFont(9), SUB(), 1);
}

/** ウィジェットを作る。family: small / medium / large / accessoryCircular / accessoryRectangular / accessoryInline */
function buildWidget(result, family, now) {
  const data = result.data || (result.cache && result.cache.data);
  const w = new ListWidget();
  w.url = CONFIG.appUrl;
  const nowMin = minuteOfDay(now);
  const dayEvents = data ? eventsOn(data.events, dateKey(now)) : [];
  w.refreshAfterDate = nextRefresh(dayEvents, now);
  const { current, upcoming } = currentAndUpcoming(dayEvents, nowMin);
  const next = upcoming[0] || null;

  // ---- ロック画面
  if (family === 'accessoryInline') {
    const text = !data
      ? 'まるっと一日'
      : current
        ? `今 ${current.title} 〜${formatHM(current.end)}`
        : next
          ? `次 ${formatHM(next.start)} ${next.title}`
          : '予定なし';
    addText(w, text, Font.systemFont(12));
    return w;
  }
  if (family === 'accessoryCircular') {
    w.addAccessoryWidgetBackground = true;
    const img = w.addImage(drawChart(dayEvents, nowMin, 60, { labels: false, innerRatio: 0.55, handColor: '#FFFFFF' }));
    img.imageSize = new Size(58, 58);
    img.centerAlignImage();
    return w;
  }
  if (family === 'accessoryRectangular') {
    if (!data) {
      addText(w, 'まるっと一日', Font.boldSystemFont(13));
      addText(w, ERROR_TEXT[result.error] || '', Font.systemFont(11), null, 2);
      return w;
    }
    const lines = [];
    if (current) lines.push([`今 ${current.title}`, `〜${formatHM(current.end)}`, true]);
    for (const e of upcoming.slice(0, current ? 2 : 3)) lines.push([e.title, formatHM(e.start), false]);
    if (lines.length === 0) lines.push(['このあとの予定はありません', '', false]);
    for (const [title, time, bold] of lines) {
      const row = w.addStack();
      row.layoutHorizontally();
      addText(row, title, bold ? Font.boldSystemFont(13) : Font.systemFont(13));
      row.addSpacer();
      if (time) addText(row, time, Font.mediumMonospacedSystemFont(12));
    }
    return w;
  }

  // ---- ホーム画面
  w.backgroundColor = BG();
  if (!data) {
    w.setPadding(14, 14, 14, 14);
    addText(w, 'まるっと一日', Font.boldSystemFont(15));
    w.addSpacer(6);
    addText(w, ERROR_TEXT[result.error] || '', Font.systemFont(12), SUB(), 4);
    w.addSpacer();
    return w;
  }

  if (family === 'small') {
    w.setPadding(10, 10, 10, 10);
    const top = w.addStack();
    top.layoutHorizontally();
    top.addSpacer();
    const img = top.addImage(drawChart(dayEvents, nowMin, 100));
    img.imageSize = new Size(100, 100);
    top.addSpacer();
    w.addSpacer(4);
    const label = current
      ? `${current.title} 〜${formatHM(current.end)}`
      : next
        ? `次 ${formatHM(next.start)} ${next.title}`
        : '予定なし';
    const t = addText(w, label, current ? Font.boldSystemFont(12) : Font.systemFont(12));
    t.centerAlignText();
    if (result.error) {
      const f = addText(w, '⚠︎ 前回の予定を表示中', Font.systemFont(8), SUB());
      f.centerAlignText();
    }
    return w;
  }

  if (family === 'medium') {
    w.setPadding(12, 12, 12, 14);
    const row = w.addStack();
    row.layoutHorizontally();
    row.centerAlignContent();
    const img = row.addImage(drawChart(dayEvents, nowMin, 128));
    img.imageSize = new Size(128, 128);
    row.addSpacer(12);
    const col = row.addStack();
    col.layoutVertically();
    col.spacing = 4;
    addText(col, dateLabel(now), Font.boldSystemFont(14));
    addEventList(col, dayEvents, nowMin, 4, 12);
    addFooter(col, result);
    return w;
  }

  // large（とそれ以上）
  w.setPadding(14, 16, 14, 16);
  const header = w.addStack();
  header.layoutHorizontally();
  addText(header, dateLabel(now), Font.boldSystemFont(16));
  header.addSpacer();
  addText(header, 'まるっと一日', Font.systemFont(11), SUB());
  w.addSpacer(6);
  const mid = w.addStack();
  mid.layoutHorizontally();
  mid.addSpacer();
  const img = mid.addImage(drawChart(dayEvents, nowMin, 170));
  img.imageSize = new Size(170, 170);
  mid.addSpacer();
  w.addSpacer(8);
  const list = w.addStack();
  list.layoutVertically();
  list.spacing = 5;
  addEventList(list, dayEvents, nowMin, 6, 13);
  w.addSpacer();
  addFooter(w, result);
  return w;
}

// ------------------------------------------------------------------ Scriptable で開いたとき（設定・プレビュー）

async function setToken() {
  const a = new Alert();
  a.title = 'トークンを設定';
  a.message = `${repoName()} を読める個人用アクセストークン（github_pat_…）を貼り付けてください。iPhone のキーチェーンにだけ保存します。`;
  a.addSecureTextField('github_pat_…', '');
  a.addAction('保存');
  a.addCancelAction('キャンセル');
  if ((await a.present()) === -1) return;
  const token = a.textFieldValue(0).trim();
  if (!token) return;
  Keychain.set(CONFIG.tokenKey, token);
  const r = await loadData();
  const done = new Alert();
  done.title = r.error ? '読み込めませんでした' : '設定しました';
  done.message = r.error
    ? ERROR_TEXT[r.error]
    : `今日の予定：${eventsOn(r.data.events, dateKey(new Date())).length}件\nホーム画面を長押しして、Scriptable のウィジェットを追加し、Script にこのスクリプトを選んでください。`;
  done.addAction('OK');
  await done.present();
}

async function menu() {
  const a = new Alert();
  a.title = 'まるっと一日 ウィジェット';
  a.message = getToken() ? `読み込み先：${repoName()}（トークン設定済み）` : 'まずトークンを設定してください';
  const actions = [];
  const add = (label, fn) => {
    a.addAction(label);
    actions.push(fn);
  };
  add(getToken() ? 'トークンを変更' : 'トークンを設定', setToken);
  add('プレビュー（小）', () => preview('small'));
  add('プレビュー（中）', () => preview('medium'));
  add('プレビュー（大）', () => preview('large'));
  if (getToken()) {
    add('トークンを削除', async () => {
      Keychain.remove(CONFIG.tokenKey);
      try {
        FileManager.local().remove(cachePath());
      } catch (_) {
        // なければよい
      }
    });
  }
  a.addCancelAction('閉じる');
  const i = await a.present();
  if (i >= 0) await actions[i]();
}

async function preview(family) {
  const w = buildWidget(await loadData(), family, new Date());
  if (family === 'small') await w.presentSmall();
  else if (family === 'medium') await w.presentMedium();
  else await w.presentLarge();
}

// ------------------------------------------------------------------ 入口

if (typeof module !== 'undefined' && module.exports && typeof Script === 'undefined') {
  // テスト用（Node.js）
  module.exports = {
    CONFIG,
    dateKey,
    formatHM,
    parseSyncText,
    eventsOn,
    currentAndUpcoming,
    nextRefresh,
    ringSectorPoints,
    errorOfStatus,
    drawChart,
    buildWidget,
    loadData,
  };
} else if (config.runsInWidget || config.runsInAccessoryWidget) {
  const w = buildWidget(await loadData(), config.widgetFamily || 'small', new Date());
  Script.setWidget(w);
  Script.complete();
} else {
  await menu();
  Script.complete();
}
