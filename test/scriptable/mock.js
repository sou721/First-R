// Scriptable の機能を Node.js でまねる（テストとプレビュー用）
// 描画は SVG、ウィジェットは HTML にする。
'use strict';
const fs = require('fs');
const path = require('path');

class Color {
  constructor(hex, alpha = 1) {
    this.hex = hex.replace('#', '');
    this.alpha = alpha;
  }
  static dynamic(light, dark) {
    const c = new Color(light.hex, light.alpha);
    c.dark = dark;
    return c;
  }
  css(dark) {
    const c = dark && this.dark ? this.dark : this;
    const n = parseInt(c.hex, 16);
    return `rgba(${(n >> 16) & 255},${(n >> 8) & 255},${n & 255},${c.alpha})`;
  }
}
class Size { constructor(w, h) { this.width = w; this.height = h; } }
class Point { constructor(x, y) { this.x = x; this.y = y; } }
class Rect { constructor(x, y, w, h) { this.x = x; this.y = y; this.width = w; this.height = h; } }
const Font = new Proxy({}, {
  get: (_, name) => (size) => ({ name: String(name), size }),
});
class Path {
  constructor() { this.d = ''; }
  move(p) { this.d += `M${p.x},${p.y} `; }
  addLine(p) { this.d += `L${p.x},${p.y} `; }
  addLines(ps) { ps.forEach((p, i) => (this.d += `${i ? 'L' : 'M'}${p.x},${p.y} `)); }
  closeSubpath() { this.d += 'Z '; }
}
class DrawContext {
  constructor() { this.items = []; this.fill = '#000'; this.stroke = '#000'; this.lw = 1; this.font = { size: 12 }; this.tc = '#000'; this.path = null; }
  addPath(p) { this.path = p; }
  setFillColor(c) { this.fill = c.css(false); }
  setStrokeColor(c) { this.stroke = c.css(false); }
  setLineWidth(w) { this.lw = w; }
  fillPath() { this.items.push(`<path d="${this.path.d}" fill="${this.fill}"/>`); }
  strokePath() { this.items.push(`<path d="${this.path.d}" fill="none" stroke="${this.stroke}" stroke-width="${this.lw}" stroke-linecap="round"/>`); }
  fillEllipse(r) { this.items.push(`<ellipse cx="${r.x + r.width / 2}" cy="${r.y + r.height / 2}" rx="${r.width / 2}" ry="${r.height / 2}" fill="${this.fill}"/>`); }
  setFont(f) { this.font = f; }
  setTextColor(c) { this.tc = c.css(false); }
  setTextAlignedCenter() {}
  drawTextInRect(t, r) {
    this.items.push(`<text x="${r.x + r.width / 2}" y="${r.y + r.height / 2}" font-size="${this.font.size}" font-weight="600" fill="${this.tc}" text-anchor="middle" dominant-baseline="central" font-family="-apple-system,sans-serif">${t}</text>`);
  }
  getImage() {
    const { width: w, height: h } = this.size;
    return { svg: `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${h}" width="100%" height="100%">${this.items.join('')}</svg>`, size: this.size };
  }
}

class Node_ {
  constructor(kind) { this.kind = kind; }
}
class WidgetStack extends Node_ {
  constructor(vertical = false) { super('stack'); this.children = []; this.vertical = vertical; this.spacing = 0; this.align = 'flex-start'; }
  layoutHorizontally() { this.vertical = false; }
  layoutVertically() { this.vertical = true; }
  centerAlignContent() { this.align = 'center'; }
  topAlignContent() { this.align = 'flex-start'; }
  addStack() { const s = new WidgetStack(); this.children.push(s); return s; }
  addText(text) { const t = new WidgetText(text); this.children.push(t); return t; }
  addImage(img) { const i = new WidgetImage(img); this.children.push(i); return i; }
  addSpacer(len) { const s = new Node_('spacer'); s.len = len; this.children.push(s); return s; }
  setPadding(t, l, b, r) { this.padding = [t, l, b, r]; }
}
class ListWidget extends WidgetStack {
  constructor() { super(true); this.kind = 'widget'; }
  async presentSmall() {}
  async presentMedium() {}
  async presentLarge() {}
}
class WidgetText extends Node_ {
  constructor(text) { super('text'); this.text = text; this.lineLimit = 0; this.textAlign = 'left'; }
  centerAlignText() { this.textAlign = 'center'; }
  leftAlignText() { this.textAlign = 'left'; }
}
class WidgetImage extends Node_ {
  constructor(image) { super('image'); this.image = image; }
  centerAlignImage() {}
}

function esc(s) {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;');
}

/** ウィジェットを HTML にする */
function toHtml(node, dark, fg) {
  switch (node.kind) {
    case 'text': {
      const f = node.font || { name: 'systemFont', size: 17 };
      const weight = /bold/i.test(f.name) ? 700 : /semibold/i.test(f.name) ? 600 : /medium/i.test(f.name) ? 500 : 400;
      const fam = /Monospaced/.test(f.name) ? 'ui-monospace,Menlo,monospace' : "-apple-system,'Hiragino Sans','Noto Sans CJK JP',sans-serif";
      const color = node.textColor ? node.textColor.css(dark) : fg;
      const clamp = node.lineLimit ? `display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:${node.lineLimit};overflow:hidden;` : '';
      return `<div style="font:${weight} ${f.size}px/1.25 ${fam};color:${color};text-align:${node.textAlign};${clamp}min-width:0;">${esc(node.text)}</div>`;
    }
    case 'image': {
      const s = node.imageSize || node.image.size;
      return `<div style="width:${s.width}px;height:${s.height}px;flex:none">${node.image.svg}</div>`;
    }
    case 'spacer':
      return node.len == null ? '<div style="flex:1 1 0"></div>' : `<div style="flex:none;width:${node.len}px;height:${node.len}px"></div>`;
    default: {
      const p = node.padding ? `padding:${node.padding[0]}px ${node.padding[3]}px ${node.padding[2]}px ${node.padding[1]}px;` : '';
      const bg = node.backgroundColor ? `background:${node.backgroundColor.css(dark)};` : '';
      const size = node.size ? `width:${node.size.width}px;height:${node.size.height}px;flex:none;` : '';
      const radius = node.cornerRadius ? `border-radius:${node.cornerRadius}px;` : '';
      const inner = node.children.map((c) => toHtml(c, dark, fg)).join('');
      const extra = node.kind === 'widget' ? 'width:100%;height:100%;justify-content:center;' : 'min-width:0;';
      return `<div style="display:flex;flex-direction:${node.vertical ? 'column' : 'row'};gap:${node.spacing || 0}px;align-items:${node.vertical ? 'stretch' : node.align};${p}${bg}${size}${radius}${extra}box-sizing:border-box;">${inner}</div>`;
    }
  }
}

/** スクリプトを読み込む（Scriptable の機能を差し替えて） */
async function loadScript(env = {}) {
  const file = path.join(__dirname, '../../web/widget/dayc-widget.js');
  const code = fs.readFileSync(file, 'utf8');
  const AsyncFunction = Object.getPrototypeOf(async () => {}).constructor;
  const globals = {
    Color, Size, Point, Rect, Font, Path, DrawContext, ListWidget,
    Request: env.Request, Keychain: env.Keychain, FileManager: env.FileManager, Alert: undefined,
    args: env.args || { widgetParameter: null }, config: undefined, Script: undefined,
  };
  const module = { exports: {} };
  const names = Object.keys(globals);
  await new AsyncFunction('module', ...names, code)(module, ...names.map((n) => globals[n]));
  return module.exports;
}

/** メモリ上のキーチェーンとファイル */
function memoryEnv() {
  const keychain = new Map();
  const files = new Map();
  return {
    keychain,
    files,
    Keychain: {
      contains: (k) => keychain.has(k),
      get: (k) => keychain.get(k),
      set: (k, v) => keychain.set(k, v),
      remove: (k) => keychain.delete(k),
    },
    FileManager: {
      local: () => ({
        documentsDirectory: () => '/docs',
        joinPath: (a, b) => `${a}/${b}`,
        fileExists: (p) => files.has(p),
        readString: (p) => files.get(p),
        writeString: (p, s) => files.set(p, s),
        remove: (p) => files.delete(p),
      }),
    },
  };
}

module.exports = { loadScript, memoryEnv, toHtml, Color };
