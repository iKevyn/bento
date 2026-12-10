import { Terminal } from './vendor/xterm.mjs'
import { FitAddon } from './vendor/addon-fit.mjs'
import { WebLinksAddon } from './vendor/addon-web-links.mjs'
import { html, render, h } from './vendor/preact.js'
import IC from './icones.js'
import { TEMAS, escuro, sistema } from './cores.js'

const { chamar, ouvir, mandar, caminho, win } = window.bento
const abas = new Map(), espera = [], telas = document.querySelector('.telas'), nav = document.querySelector('nav')
let on = null, v = null
const CORES = { working: '#e0a83c', attention: '#e0604a', done: '#5fae78' }
const NOMES = ['black', 'red', 'green', 'yellow', 'blue', 'magenta', 'cyan', 'white', 'brightBlack', 'brightRed', 'brightGreen', 'brightYellow', 'brightBlue', 'brightMagenta', 'brightCyan', 'brightWhite']
const Ic = n => html`<svg class="ic" width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${IC[n].map(([t, a]) => h(t, a))}</svg>`

const paleta = () => TEMAS[v.themeId][escuro(v) ? 'escuro' : 'claro']
const opcoes = () => {
  const p = paleta(), theme = { background: p.bg, foreground: p.fg, cursor: p.cursor, cursorAccent: p.bg, selectionBackground: p.sel }
  NOMES.forEach((n, i) => { theme[n] = '#' + p.ansi[i] })
  return { theme, fontFamily: `'${v.fontFamily}', 'Cascadia Mono', Consolas, Menlo, monospace`, fontSize: v.fontSize, cursorStyle: v.cursor, cursorBlink: v.cursorBlink }
}
const barra = () => render(html`${[...abas.values()].map(a => html`<div class=${'aba' + (a.id === on ? ' on' : '')} onMouseDown=${() => mostra(a.id)}>${CORES[a.estado] && html`<i style=${{ background: CORES[a.estado] }} />`}<span>${a.titulo}</span><button class="dot" title="Fechar (Ctrl+Shift+W)" onClick=${() => mandar('pty:fechar', a.id)}>${Ic('x')}</button></div>`)}
  <button class="dot" title="Nova aba (Ctrl+Shift+T)" onClick=${() => mandar('pty:abrir', { tipo: 'shell' })}>${Ic('plus')}</button><button class="dot" title="Aba com Claude" onClick=${() => mandar('pty:abrir', { tipo: 'claude' })}>${Ic('terminal')}</button>`, nav)
function cabe(a) { if (!a) return; a.fit.fit(); mandar('pty:tamanho', { id: a.id, c: a.t.cols, l: a.t.rows }) }
function mostra(id) { on = id; for (const a of abas.values()) a.el.hidden = a.id !== id; barra(); const a = abas.get(id); cabe(a); setTimeout(() => a?.t.focus(), 0) }
function visual() {
  const p = paleta()
  document.body.style.cssText = `background:${p.bg};color:${p.fg};--pad:${v.padding}px;--line:#8886;--mute:#888c;--lacca:${p.cursor}`
  for (const a of abas.values()) Object.assign(a.t.options, opcoes())
  mandar('barra', { tinta: p.fg }); cabe(abas.get(on))
}
const fonte = n => chamar('prefs', { fontSize: Math.max(8, Math.min(32, n)) })

function nova({ id, titulo }) {
  const el = telas.appendChild(document.createElement('div'))
  const t = new Terminal({ ...opcoes(), allowProposedApi: true, scrollback: 10000, ...(win ? { windowsPty: { backend: 'conpty', buildNumber: 22621 } } : {}) }), fit = new FitAddon()
  t.loadAddon(fit); t.loadAddon(new WebLinksAddon((_e, u) => chamar('link', u)))
  t.open(el)
  t.onData(d => mandar('pty:escrever', { id, d }))
  t.onTitleChange(s => { const n = s.split(/[\\/]/).pop().replace(/\.exe$/i, ''); if (n) { a.titulo = n; barra() } })
  // Ctrl+C copia se tiver seleção, senão interrompe; Ctrl+V cola
  t.attachCustomKeyEventHandler(e => {
    if (e.type !== 'keydown' || !e.ctrlKey || e.altKey) return true
    const k = e.key.toLowerCase(), l = [...abas.keys()]
    const f = { c: (e.shiftKey || t.hasSelection()) && (() => { if (t.hasSelection()) navigator.clipboard.writeText(t.getSelection()); t.clearSelection() }), v: () => {}, t: e.shiftKey && (() => mandar('pty:abrir', { tipo: 'shell' })), w: e.shiftKey && (() => mandar('pty:fechar', on)),
      tab: () => mostra(l[(l.indexOf(on) + (e.shiftKey ? -1 : 1) + l.length) % l.length]), '=': () => fonte(v.fontSize + 1), '+': () => fonte(v.fontSize + 1), '-': () => fonte(v.fontSize - 1), 0: () => fonte(14) }[k]
    if (!f) return true
    f(); if (k !== 'v') e.preventDefault() // no Ctrl+V o próprio navegador cola
    return false
  })
  el.addEventListener('dragover', e => e.preventDefault())
  el.addEventListener('drop', e => { e.preventDefault(); t.paste([...e.dataTransfer.files].map(caminho).map(p => /\s/.test(p) ? `"${p}"` : p).join(' ')); t.focus() })
  const a = { id, titulo, t, fit, el, estado: '' }
  abas.set(id, a); mostra(id)
}
const pronto = f => d => v ? f(d) : espera.push(() => f(d))
ouvir('aba', pronto(nova))
ouvir('dados', pronto(({ id, d }) => abas.get(id)?.t.write(d)))
ouvir('estado', pronto(({ id, s }) => { const a = abas.get(id); if (a) { a.estado = s; barra() } }))
ouvir('fechou', pronto(id => { const a = abas.get(id); if (!a) return; a.t.dispose(); a.el.remove(); abas.delete(id); if (!abas.size) return window.close(); if (on === id) mostra([...abas.keys()].at(-1)); else barra() }))
ouvir('prefs', n => { v = n; visual() })
sistema.addEventListener('change', () => v && visual())
new ResizeObserver(() => cabe(abas.get(on))).observe(telas)
v = (await chamar('tudo')).prefs
await Promise.allSettled([document.fonts.load(`14px '${v.fontFamily}'`)])
visual(); barra(); espera.forEach(f => f())
