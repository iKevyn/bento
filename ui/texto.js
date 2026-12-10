import { html } from './vendor/preact.js'
const pad = n => String(n).padStart(2, '0')
export const hora = d => { d = new Date(d); return pad(d.getHours()) + ':' + pad(d.getMinutes()) }
const dia0 = d => new Date(d).setHours(0, 0, 0, 0)
const dif = d => Math.round((dia0(Date.now()) - dia0(d)) / 864e5)
export const diaMes = d => { d = new Date(d); return pad(d.getDate()) + '/' + pad(d.getMonth() + 1) }
export const quando = d => dif(d) <= 0 ? hora(d) : dif(d) === 1 ? 'ontem' : diaMes(d)
export function diaNome(d) {
  if (dif(d) <= 0) return 'Hoje'
  if (dif(d) === 1) return 'Ontem'
  const s = new Date(d).toLocaleDateString('pt-BR', new Date(d).getFullYear() === new Date().getFullYear() ? { weekday: 'long', day: 'numeric', month: 'long' } : { day: 'numeric', month: 'long', year: 'numeric' })
  return s[0].toUpperCase() + s.slice(1)
}
export function relativo(d) {
  const n = dif(d), f = new Intl.RelativeTimeFormat('pt-BR', { numeric: 'auto' })
  return n < 30 ? f.format(-n, 'day') : f.format(-Math.round(n / 30), 'month')
}
export const base = p => String(p || '').split(/[\\/]/).pop()
export const linha = s => { const t = String(s ?? '').replace(/\r?\n/g, ' ').trim(); return t.length > 140 ? t.slice(0, 140) + '…' : t }
export const abrir = e => { e.preventDefault(); e.stopPropagation(); window.bento.chamar('link', e.currentTarget.href) }

/** markdown simples → elementos (nunca innerHTML) */
const RE = /(`[^`\n]+`)|\*\*([^*]+(?:\*(?!\*)[^*]*)*)\*\*|\[([^\]\n]+)\]\(((?:[^()\s]|\([^()\s]*\))+)\)|(https?:\/\/[^\s<>"'`]+[^\s<>"'`.,;:!?)\]*])|~~([^~\n]+)~~|(?<![\w*])\*([^*\s][^*\n]*?)\*(?![\w*])|(?<![\w])_([^_\s][^_\n]*?)_(?![\w])/g
export function inline(s) {
  const out = []
  let i = 0
  for (const m of s.matchAll(RE)) {
    if (m.index > i) out.push(s.slice(i, m.index))
    i = m.index + m[0].length
    if (m[1]) out.push(html`<code>${m[1].slice(1, -1)}</code>`)
    else if (m[2]) out.push(html`<b>${inline(m[2])}</b>`)
    else if (m[3]) out.push(/^https?:/.test(m[4]) ? html`<a href=${m[4]} title=${m[4]} onClick=${abrir}>${inline(m[3])}</a>` : html`<span title=${m[4]}>${inline(m[3])}</span>`)
    else if (m[5]) out.push(html`<a href=${m[5]} onClick=${abrir}>${m[5]}</a>`)
    else if (m[6]) out.push(html`<s>${m[6]}</s>`)
    else out.push(html`<i>${m[7] || m[8]}</i>`)
  }
  if (i < s.length) out.push(s.slice(i))
  return out
}
const celulas = l => l.trim().replace(/^\||\|$/g, '').split(/(?<!\\)\|/).map(c => c.trim())
export function md(s) {
  const ls = s.split('\n')
  if (ls.length > 1 && ls[0].includes('|') && /^\s*\|?[\s:|-]+\|[\s:|-]*$/.test(ls[1])) {
    return html`<div class="tabela"><table><thead><tr>${celulas(ls[0]).map(c => html`<th>${inline(c)}</th>`)}</tr></thead>
      <tbody>${ls.slice(2).filter(l => l.trim()).map(l => html`<tr>${celulas(l).map(c => html`<td>${inline(c)}</td>`)}</tr>`)}</tbody></table></div>`
  }
  return inline(ls.map(l => l.replace(/^#{1,6} (.*)$/, (_, t) => `**${t.replaceAll('**', '')}**`).replace(/^(\s*)[-*] /, '$1• ')).join('\n'))
}

/** cada parágrafo vira um balão; bloco de código vira balão próprio */
export function paragrafos(s) {
  const out = []
  s.split('```').forEach((p, i) => {
    if (i % 2) {
      const l = p.split('\n')
      if (l.length > 1 && !l[0].includes(' ')) l.shift()
      const t = l.join('\n').replace(/^\n+|\s+$/g, '')
      if (t) out.push({ code: true, text: t })
    } else for (const t of p.split(/\n\s*\n/)) if (t.trim()) out.push({ code: false, text: t.replace(/^\n+|\s+$/g, '') })
  })
  return out.length ? out : [{ code: false, text: ' ' }]
}
const links = s => [...new Set(s.match(/https?:\/\/[^\s<>"'`)\]*|]+[^\s<>"'`.,;:!?)\]*|]/g) || [])].slice(0, 2)

function contar(body, novo) {
  const l = body.split('\n'), m = l.filter(x => x[0] === '+').map(x => x.slice(1)), d = l.filter(x => x[0] === '-').map(x => x.slice(1))
  return novo ? [m.length, 0] : [m.filter(x => !d.includes(x)).length, d.filter(x => !m.includes(x)).length]
}
function arquivos(tools) {
  const m = new Map()
  for (const t of tools) if (['Edit', 'MultiEdit', 'Write'].includes(t.toolName) && t.finished && !t.isError && t.detail) {
    const [a, d] = contar(t.body || '', t.toolName === 'Write'), v = m.get(t.detail)
    m.set(t.detail, { tipo: 'file', id: 'f' + t.id, tool: t, add: a + (v?.add || 0), del: d + (v?.del || 0) })
  }
  return [...m.values()].slice(0, 4)
}

/** itens → dias → linhas (balões agrupados, passos, notas) */
export function montar(items) {
  const dias = []
  let rows = [], eu = [], bits = [], tools = [], files = [], dia = null
  const fEu = () => { if (eu.length) rows.push({ tipo: 'eu', id: 'u' + eu[0].id, itens: eu }); eu = [] }
  const fCl = () => {
    const asks = []
    while (bits.at(-1)?.tipo === 'ask') asks.unshift(bits.pop())
    bits.push(...files, ...asks); files = []
    if (bits.length) rows.push({ tipo: 'claude', id: 'c' + bits[0].id, bits })
    bits = []
  }
  const fTo = () => { if (!tools.length) return; fCl(); rows.push({ tipo: 'passos', id: 's' + tools[0].id, tools }); files = arquivos(tools); tools = [] }
  const fecha = () => { fTo(); fEu(); fCl(); if (rows.length) dias.push({ dia, rows }); rows = [] }
  for (const it of items) {
    if (it.kind === 'text' && !it.text.trim()) continue
    const d = dia0(it.date)
    if (d !== dia) { fecha(); dia = d }
    if (it.kind === 'user') { fTo(); fCl(); eu.push(it) }
    else if (it.kind === 'note') { fTo(); fEu(); fCl(); rows.push({ tipo: 'nota', id: it.id, it }) }
    else if (it.kind === 'tool') { fEu(); tools.push(it) }
    else {
      fTo(); fEu()
      if (it.kind === 'ask') { bits.push({ tipo: 'ask', id: it.id, it }); continue }
      paragrafos(it.text).forEach((p, i) => bits.push({ tipo: 'text', id: it.id + '#' + i, it, parte: i, ...p }))
      if (!it.live) links(it.text).forEach((u, i) => bits.push({ tipo: 'link', id: it.id + '@' + i, url: u }))
    }
  }
  fecha()
  return dias
}
export function ultimas(dias, n) {
  const out = []
  for (const d of [...dias].reverse()) { if (n <= 0) break; const r = d.rows.slice(-n); n -= r.length; out.unshift({ ...d, rows: r }) }
  return out
}

/** "leu 2 arquivos e editou timer.tpl" */
export function resumo(tools) {
  const n = (...k) => tools.filter(t => k.includes(t.toolName)), out = []
  const q = (l, um, v) => { if (l.length) out.push(l.length === 1 ? um : v(l.length)) }
  const arq = (l, v) => { const a = [...new Set(l.map(t => base(t.detail)).filter(Boolean))]; if (a.length) out.push(a.length <= 2 ? v + ' ' + a.join(' e ') : `${v} ${a.length} arquivos`) }
  q(n('Read'), 'leu 1 arquivo', x => `leu ${x} arquivos`)
  q(n('Grep', 'Glob'), 'procurou 1 vez', x => `procurou ${x} vezes`)
  arq(n('Edit', 'MultiEdit'), 'editou'); arq(n('Write'), 'criou')
  q(n('Bash', 'PowerShell'), 'rodou 1 comando', x => `rodou ${x} comandos`)
  q(n('WebFetch', 'WebSearch'), 'olhou 1 página', x => `olhou ${x} páginas`)
  q(n('Agent', 'Task'), 'chamou 1 ajudante', x => `chamou ${x} ajudantes`)
  const c = ['Read', 'Grep', 'Glob', 'Edit', 'MultiEdit', 'Write', 'Bash', 'PowerShell', 'WebFetch', 'WebSearch', 'Agent', 'Task']
  q(tools.filter(t => !c.includes(t.toolName)), 'usou 1 ferramenta', x => `usou ${x} ferramentas`)
  return out.length < 2 ? out[0] || 'trabalhou' : out.slice(0, -1).join(', ') + ' e ' + out.at(-1)
}

/** mexe em loja no ar, apaga ou manda algo pra fora: o clique só preenche o campo */
export const delicada = t => /\b(public|publiq|apag|delet|exclu|remov|envi|mand|deploy|live|no ar|sobe|subir|push|merge|ativ|revert)/i.test(t.normalize('NFD').replace(/[̀-ͯ]/g, ''))

const VERBOS = 'Accomplishing Actualizing Baking Booping Brewing Calculating Cerebrating Channelling Churning Clauding Coalescing Cogitating Combobulating Computing Concocting Conjuring Considering Contemplating Cooking Crafting Crunching Deciphering Deliberating Discombobulating Divining Elucidating Envisioning Fermenting Finagling Flibbertigibbeting Forging Frolicking Generating Germinating Hatching Herding Honking Hustling Ideating Imagining Incubating Inferring Jiving Manifesting Marinating Meandering Moseying Mulling Musing Noodling Percolating Perusing Philosophising Pondering Pontificating Processing Puttering Puzzling Reticulating Ruminating Schlepping Shimmying Simmering Smooshing Spelunking Spinning Stewing Synthesizing Thinking Tinkering Transmuting Unfurling Unravelling Vibing Wandering Whirring Wibbling Wrangling Zigzagging'.split(' ')
export function verbo(id) {
  let h = 5381
  for (const c of id.slice(0, 16)) h = (h * 33 + c.charCodeAt(0)) % 1e9
  return VERBOS[(h + Math.floor(Date.now() / 3200) * 7919) % VERBOS.length] + '…'
}
