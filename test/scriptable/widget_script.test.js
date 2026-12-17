// Scriptable 用ウィジェット（web/widget/dayc-widget.js）のテスト
// 実行：node --test test/scriptable/
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');
const { loadScript, memoryEnv, toHtml } = require('./mock');

const TOKEN = 'test-token-123'; // 仮のトークン（本物ではない）
const fixture = fs.readFileSync(path.join(__dirname, 'fixture_data.json'), 'utf8');
const DAY = new Date(2026, 11, 17, 10, 30); // 12/17 10:30

/** 返す内容を決められる Request */
function fakeRequest(handler, log) {
  return class {
    constructor(url) { this.url = url; this.headers = {}; }
    async loadString() {
      log.push({ url: this.url, headers: { ...this.headers } });
      const r = await handler(this);
      this.response = { statusCode: r.status };
      return r.body;
    }
  };
}

async function setup({ token = TOKEN, handler = async () => ({ status: 200, body: fixture }) } = {}) {
  const env = memoryEnv();
  const log = [];
  if (token) env.keychain.set('dayc_sync_token', token);
  env.Request = fakeRequest(handler, log);
  const s = await loadScript(env);
  return { s, env, log };
}

test('アプリが書いた data.json を読める（削除済みは出さない）', async () => {
  const { s } = await setup();
  const { events } = s.parseSyncText(fixture);
  const today = s.eventsOn(events, '2026-12-17');
  assert.deepEqual(today.map((e) => e.title), ['睡眠', '朝ごはん', '勉強', '昼ごはん', '散歩', '夕ごはん', '読書', '睡眠']);
  assert.equal(today[0].start, 0);
  assert.equal(today[0].end, 420);
  assert.ok(!events.some((e) => e.title === '消した予定'));
  assert.equal(s.eventsOn(events, '2026-12-16').length, 1);
});

test('形式が違えば読まない。空なら予定なし', async () => {
  const { s } = await setup();
  assert.throws(() => s.parseSyncText('not json'));
  assert.throws(() => s.parseSyncText('{"format":"other"}'));
  assert.throws(() => s.parseSyncText('{"format":"dayc-sync","version":2,"collections":{}}'));
  assert.deepEqual(s.parseSyncText('').events, []);
  // 壊れた予定は飛ばす
  const odd = JSON.stringify({
    format: 'dayc-sync',
    version: 1,
    collections: { events: { a: { u: 1, d: { date: '2026-12-17', startMinute: 600, endMinute: 500 } }, b: { u: 1, x: 1 } } },
  });
  assert.deepEqual(s.parseSyncText(odd).events, []);
});

test('今の予定と次の予定', async () => {
  const { s } = await setup();
  const today = s.eventsOn(s.parseSyncText(fixture).events, '2026-12-17');
  const r = s.currentAndUpcoming(today, 10 * 60 + 30);
  assert.equal(r.current.title, '勉強');
  assert.equal(r.upcoming[0].title, '昼ごはん');
  const gap = s.currentAndUpcoming(today, 8 * 60);
  assert.equal(gap.current, null);
  assert.equal(gap.upcoming[0].title, '勉強');
});

test('描き直す時刻：次の予定の区切り、早くても5分後、遅くても15分後か日付が変わるとき', async () => {
  const { s } = await setup();
  const today = s.eventsOn(s.parseSyncText(fixture).events, '2026-12-17');
  const at = (h, m) => new Date(2026, 11, 17, h, m);
  assert.deepEqual(s.nextRefresh(today, at(11, 50)), at(12, 0));
  assert.deepEqual(s.nextRefresh(today, at(11, 58)), at(12, 3));
  assert.deepEqual(s.nextRefresh(today, at(16, 0)), at(16, 15));
  assert.ok(s.nextRefresh([], at(23, 55)) <= new Date(2026, 11, 18, 0, 1));
});

test('ドーナツの扇は外側と内側の半径に乗る', async () => {
  const { s } = await setup();
  const pts = s.ringSectorPoints(50, 50, 40, 20, 0, 360);
  const r = pts.map(([x, y]) => Math.round(Math.hypot(x - 50, y - 50)));
  assert.ok(r.every((v) => v === 40 || v === 20));
  // 0時は真上、6時は右
  assert.deepEqual(pts[0].map(Math.round), [50, 10]);
  const half = pts.length / 2 - 1;
  assert.deepEqual(pts[half].map(Math.round), [90, 50]);
});

test('読み込み：トークンは Authorization だけに入り、URL・保存した予定には入らない', async () => {
  const { s, env, log } = await setup();
  const r = await s.loadData();
  assert.equal(r.error, undefined);
  assert.equal(log.length, 1);
  assert.match(log[0].url, /^https:\/\/api\.github\.com\/repos\/sou721\/dayc-data\/contents\/data\.json\?t=\d+$/);
  assert.equal(log[0].headers.Authorization, `Bearer ${TOKEN}`);
  assert.equal(log[0].headers.Accept, 'application/vnd.github.raw+json');
  assert.ok(!log[0].url.includes(TOKEN));
  const cache = [...env.files.values()].join('');
  assert.ok(cache.length > 0);
  assert.ok(!cache.includes(TOKEN));
});

test('トークンがなければ通信しない', async () => {
  const { s, log } = await setup({ token: '' });
  const r = await s.loadData();
  assert.equal(r.error, 'noToken');
  assert.equal(log.length, 0);
});

test('失敗したら前回の予定を使い、エラーの種類だけを返す', async () => {
  let mode = 'ok';
  const { s } = await setup({
    handler: async () => {
      if (mode === 'offline') throw new Error(`offline ${TOKEN}`);
      if (mode === '401') return { status: 401, body: '{"message":"Bad credentials"}' };
      if (mode === 'bad') return { status: 200, body: 'broken' };
      return { status: 200, body: fixture };
    },
  });
  await s.loadData(); // 一度成功して保存
  for (const [m, err] of [['offline', 'network'], ['401', 'badToken'], ['bad', 'badData']]) {
    mode = m;
    const r = await s.loadData();
    assert.equal(r.error, err);
    assert.equal(r.cache.data.events.length, 9);
    assert.ok(!JSON.stringify(r).includes(TOKEN));
  }
  assert.equal(s.errorOfStatus(404), 'notFound');
  assert.equal(s.errorOfStatus(403), 'forbidden');
  assert.equal(s.errorOfStatus(500), 'http');
});

test('すべての大きさのウィジェットを作れる', async () => {
  const { s } = await setup();
  const r = await s.loadData();
  for (const fam of ['small', 'medium', 'large', 'extraLarge', 'accessoryCircular', 'accessoryRectangular', 'accessoryInline']) {
    const w = s.buildWidget(r, fam, DAY);
    assert.equal(w.url, 'https://sou721.github.io/First-R/');
    const html = toHtml(w, false, '#000');
    if (fam !== 'accessoryCircular') assert.match(html, /勉強/, fam);
    assert.ok(w.refreshAfterDate > DAY);
  }
  const small = toHtml(s.buildWidget(r, 'small', DAY), false, '#000');
  assert.match(small, /勉強 〜12:00/);
  const inline = toHtml(s.buildWidget(r, 'accessoryInline', new Date(2026, 11, 17, 8, 0)), false, '#000');
  assert.match(inline, /次 9:00 勉強/);
});

test('予定が読めないときは、理由を表示する', async () => {
  const { s } = await setup({ token: '' });
  const r = await s.loadData();
  for (const fam of ['small', 'medium', 'large', 'accessoryRectangular']) {
    const html = toHtml(s.buildWidget(r, fam, DAY), false, '#000');
    assert.match(html, /トークンを設定/, fam);
  }
});
