import { html, render, useState, useEffect, useLayoutEffect, useRef, useMemo } from './vendor/preact.js'
import IC from './icones.js'
import { h } from './vendor/preact.js'
import { Sushi, sushi, papel } from './sushi.js'
import { paleta, TEMAS, escuro, sistema } from './cores.js'
import * as T from './texto.js'
import { tocar, gravar } from './audio.js'

const { chamar, ouvir, mandar, caminho } = window.bento
// atalhos escritos do jeito do sistema: Ctrl+Shift+M no Windows, ⇧⌘M no Mac
const MAC = !window.bento.win && /Mac/.test(navigator.platform)
const tecla = s => MAC ? String(s).replace(/Ctrl\+Shift\+/g, '⇧⌘').replace(/Ctrl\+/g, '⌘').replace(/Ctrl /g, '⌘') : s

// estado

const S = { nova: null, atualizando: false, clientes: [], arquivo: null, tutorial: false, tutPasso: 0, convs: new Map(), ordem: [], sel: null, v: null, busca: '', filtro: 0, trilha: false, central: { msgs: [], pensando: false }, historico: false, sobre: null, edicao: {}, zap: null, zapAberto: false, ajustes: false, menu: null, renomeando: null, desfazer: null, uso: null, login: true, toast: null }
let agendado
const pinta = () => { agendado ??= requestAnimationFrame(() => { agendado = null; render(html`<${App} />`, document.getElementById('app')) }) }
const muda = o => { Object.assign(S, o); pinta() }
const lista = () => S.ordem.map(id => S.convs.get(id)).filter(Boolean).reverse()
const atual = () => S.convs.get(S.sel)
const rascunhos = new Map() // texto, citação e o que está aberto, por conversa
const ui = id => { if (!rascunhos.has(id)) rascunhos.set(id, { texto: '', cita: null, abertos: new Set(), linhas: 30, foco: null }); return rascunhos.get(id) }
const ajusta = p => { Object.assign(S.v, p); pinta(); chamar('prefs', p) }
const focar = () => setTimeout(() => (document.querySelector('.cartaoConv .compor textarea') || document.querySelector('.centralCampo textarea'))?.focus(), 40)
const seleciona = id => { S.trilha = false; if (id !== S.sel) { S.sel = id; chamar('selecionar', id) } pinta() }
const nova = async () => { S.trilha = false; S.filtro = 0; S.busca = ''; S.sel = await chamar('nova'); pinta(); focar() }
const toast = t => { muda({ toast: t }); clearTimeout(toast.t); toast.t = setTimeout(() => muda({ toast: null }), 3500) }
const anexa = (u, caminhos) => {
  u.texto += (u.texto && !/\s$/.test(u.texto) ? ' ' : '') + caminhos.map(p => /\s/.test(p) ? `"${p}"` : p).join(' ') + ' '
  pinta(); focar()
}

ouvir('conversa', ({ mudou, ...m }) => {
  const c = S.convs.get(m.id) || { items: [] }
  if (mudou.length) {
    const pos = new Map(c.items.map((i, n) => [i.id, n])), items = [...c.items]
    for (const it of mudou) { if (pos.has(it.id)) items[pos.get(it.id)] = it; else { pos.set(it.id, items.length); items.push(it) } }
    c.items = items
  }
  S.convs.set(m.id, Object.assign(c, m)); pinta()
})
ouvir('ordem', ({ ids, selecionada }) => muda({ ordem: ids, sel: selecionada }))
ouvir('desfazer', d => muda({ desfazer: d }))
ouvir('prefs', v => muda({ v }))
ouvir('som', n => tocar(n, S.v))
ouvir('semLogin', () => muda({ login: false }))
ouvir('login', ok => { muda({ login: ok !== false }); if (ok) lerUso() })
ouvir('trilha', () => muda({ trilha: true, sel: null }))
ouvir('central', c => muda({ central: c }))
sistema.addEventListener('change', pinta)

let lendo
async function lerUso() {
  if (lendo || !S.login) return
  lendo = true
  const u = await chamar('uso').catch(() => null)
  lendo = false
  if (u) muda({ uso: u })
}

// peças

const Ic = ({ n, t = 15 }) => html`<svg class="ic" width=${t} height=${t} viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${(IC[n] || []).map(([tag, a]) => h(tag, a))}</svg>`
const Bt = ({ n, dica, c = '', t, ...r }) => html`<button class=${'dot ' + c} title=${tecla(dica)} aria-label=${tecla(dica)} ...${r}><${Ic} n=${n} t=${t} /></button>`
const Roda = () => html`<span class="roda" />`
const abreMenu = (e, itens) => { e.preventDefault(); e.stopPropagation(); muda({ menu: { x: e.clientX, y: e.clientY, itens } }) }
const deBotao = (e, itens) => { const r = e.currentTarget.getBoundingClientRect(); e.stopPropagation(); muda({ menu: { x: r.left, y: r.bottom + 6, itens } }) }

function Menu() {
  const ref = useRef(), { x, y, itens } = S.menu
  useLayoutEffect(() => {
    const r = ref.current.getBoundingClientRect()
    ref.current.style.left = Math.max(8, Math.min(x, innerWidth - r.width - 8)) + 'px'
    ref.current.style.top = Math.max(8, Math.min(y, innerHeight - r.height - 8)) + 'px'
  }, [S.menu])
  return html`<div class="fundoMenu" onMouseDown=${() => muda({ menu: null })} onContextMenu=${e => { e.preventDefault(); muda({ menu: null }) }}>
    <div class="menu" ref=${ref} role="menu" onMouseDown=${e => e.stopPropagation()}>${itens.filter(Boolean).map(i => i === '-' ? html`<hr />` : i.info ? html`<p>${i.info}</p>` :
      html`<button role="menuitem" class=${i.mal ? 'mal' : ''} onClick=${() => { muda({ menu: null }); i.f() }}><span>${i.t}</span>${i.ok && html`<${Ic} n="check" t=${13} />`}${i.k && html`<kbd>${tecla(i.k)}</kbd>`}</button>`)}</div></div>`
}

function Verbo({ id }) {
  const [, f] = useState(0)
  useEffect(() => { const t = setInterval(() => f(x => x + 1), 800); return () => clearInterval(t) }, [])
  return html`<span>${T.verbo(id)}</span>`
}
const limpo = s => ' ' + String(s).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(Boolean).join(' ') + ' '
// apelido mais comprido ganha; primeiro no "Cliente · …", depois no título todo
function marca(titulo) {
  const apelidos = S.clientes.flatMap(m => m.apelidos.map(a => [limpo(a), m])).filter(([a]) => a.trim()).sort((a, b) => b[0].length - a[0].length)
  const acha = t => apelidos.find(([a]) => limpo(t).includes(a))?.[1]
  return acha(titulo.split(' · ')[0]) || acha(titulo)
}
const Rosto = ({ c, w, anima }) => { const m = marca(c.title); return m?.logo ? html`<img class=${'logo sushi ' + (anima || '')} src=${m.logo} width=${w * 1.25} height=${w * 1.25} alt=${m.nome} />` : html`<${Sushi} id=${c.sushiId} w=${w} anima=${anima} />` }
const Avatar = ({ c, t = 46 }) => html`<span class="avatar" style=${{ width: t + 'px', height: t + 'px' }}>
  <${Rosto} c=${c} w=${t * .62} anima=${c.state === 'working' ? 'trab' : c.state === 'attention' || c.state === 'done' || c.unread ? 'pula' : ''} />
  ${c.state !== 'idle' && html`<i class=${c.state} style=${{ width: t * .27 + 'px', height: t * .27 + 'px' }} />`}</span>`

function Medidor({ nome, j }) {
  const cor = j.pct >= 90 ? '#d6382e' : j.pct >= 70 ? 'var(--amber)' : 'var(--ok)'
  return html`<span class="med">${nome}<span class="trilho"><i style=${{ width: Math.max(7, Math.min(100, j.pct)) + '%', background: cor }} /></span><b style=${{ color: j.pct >= 70 ? cor : '' }}>${j.pct}%</b></span>`
}
function Uso({ curta }) {
  const u = S.uso
  if (!u || Date.now() - u.lido > 9e5) return null // leitura velha engana
  const s = u.sessao, dica = ['Quanto do limite do Claude já foi usado', s.volta && 'Sessão zera às ' + T.hora(s.volta), u.semana?.volta && `Semana zera em ${T.diaMes(u.semana.volta)} ${T.hora(u.semana.volta)}`, `Lido às ${T.hora(u.lido)}. Clique pra atualizar`].filter(Boolean).join('\n')
  return html`<button class="uso" title=${dica} onClick=${lerUso}><${Medidor} nome="Sessão" j=${s} />
    ${!curta && s.volta && html`<span class="zera">${s.pct >= 90 ? 'acabando, ' : ''}zera às ${T.hora(s.volta)}</span>`}${!curta && u.semana && html`<${Medidor} nome="Semana" j=${u.semana} />`}</button>`
}

// lista de conversas

const previa = c => {
  const l = c.items.findLast(i => i.kind !== 'note')
  return !l ? 'Conversa nova' : l.kind === 'user' ? 'Você: ' + T.linha(l.text) : l.kind === 'text' ? T.linha(l.text).replace(/\*\*|`/g, '') : l.title || ''
}
const menuConv = c => [
  { t: 'Renomear', f: () => muda({ renomeando: c.id, sel: c.id }) },
  { t: 'Abrir pasta', f: () => chamar('mostrarPasta', c.id) },
  c.sessionId && { t: 'Continuar no terminal', f: async () => { if (!await chamar('noTerminal', c.id)) toast('Espera ele terminar pra continuar no terminal') } },
  { t: 'Arquivar', k: 'Ctrl+W', f: () => chamar('concluir', c.id) }, '-',
  { t: 'Apagar conversa', mal: true, f: () => chamar('apagar', c.id) }]


async function verArquivo() { muda({ arquivo: { itens: await chamar('arquivadas'), busca: '' } }) }
function Arquivadas() {
  const a = S.arquivo, b = limpo(a.busca).trim()
  const l = a.itens.filter(i => !b || limpo(i.title + ' ' + i.pedidos).includes(b))
  return html`<div class="fundoModal" onMouseDown=${e => { if (e.target === e.currentTarget) muda({ arquivo: null }) }}><div class="modal" role="dialog" aria-label="Arquivadas"><header><h1>Arquivadas</h1><${Bt} n="x" dica="Fechar (Esc)" c="cheio" onClick=${() => muda({ arquivo: null })} /></header><div class="rola">
    <label class="busca"><${Ic} n="search" t=${14} /><input placeholder="Buscar" value=${a.busca} onInput=${e => { a.busca = e.target.value; pinta() }} /></label>
    ${l.map(i => html`<div class="linha" key=${i.id} onClick=${() => { muda({ arquivo: null }); chamar('retomar', i.id) }}><${Avatar} c=${{ ...i, state: 'idle' }} t=${34} />
      <div class="corpo"><div class="l1"><b>${i.title}</b><time>${T.quando(i.quando)}</time></div></div>
      <${Bt} n="x" t=${12} dica="Apagar de vez" onClick=${async e => { e.stopPropagation(); if (e.currentTarget.dataset.certo) { await chamar('apagarArquivada', i.id); verArquivo() } else { e.currentTarget.dataset.certo = 1; toast('Clica de novo pra apagar de vez') } }} /></div>`)}
    ${!l.length && html`<p class="nada">${a.itens.length ? 'Nada com esse nome' : 'Nada arquivado ainda'}</p>`}</div></div></div>`
}

async function atualizar() {
  muda({ atualizando: true })
  const r = await chamar('atualizar')
  if (r !== 'ok') { muda({ atualizando: false }); if (r !== 'cancelado') toast('Não consegui atualizar: ' + r) }
}
const procurar = async () => { const v = await chamar('procurarAtualizacao'); if (v) muda({ nova: v }) }

// balões

const ICONE = { Bash: 'terminal', PowerShell: 'terminal', Read: 'file-text', Edit: 'pencil', MultiEdit: 'pencil', Write: 'file-plus', Grep: 'search', Glob: 'search', WebFetch: 'globe', WebSearch: 'globe', Task: 'users', Agent: 'users', TodoWrite: 'list-checks' }
const Codigo = ({ t, diff }) => html`<div class="linhas"><div>${t.split('\n').slice(0, 120).map(l => html`<div class=${diff && l[0] === '+' ? 'add' : diff && l[0] === '-' ? 'del' : ''}>${l || ' '}</div>`)}</div></div>`
const Cita = ({ t, nome = 'Claude' }) => html`<div class="cita"><b>${nome}</b><span>${T.linha(t)}</span></div>`
const verPasso = (u, id) => { u.foco = id; ajusta({ showSteps: true }); u.mostra = true; pinta() }

function Texto({ b, pos, c, u }) {
  const k = 'mais' + b.id, longo = !b.code && !b.it.live && (b.text.length > 650 || b.text.split('\n').length > 9) && !/^\s*\|/.test(b.text), aberto = u.abertos.has(k)
  const coracao = b.it.hearts?.includes(b.parte)
  return html`<div class=${'balao dele ' + pos + (coracao ? ' amado' : '') + (b.code ? ' cod' : '')} onDblClick=${() => chamar('coracao', c.id, b.it.id, b.parte)}>
    ${b.code ? html`<pre>${b.text}</pre>` : html`<div class=${'txt' + (longo && !aberto ? ' curto' : '')}>${T.md(b.text)}</div>`}
    ${longo && html`<button class="mais" onClick=${() => { aberto ? u.abertos.delete(k) : u.abertos.add(k); pinta() }}>${aberto ? 'ler menos' : 'ler mais'}</button>`}
    ${pos.includes('fim') && !b.it.live && html`<time>${T.hora(b.it.date)}</time>`}
    ${coracao && html`<span class="heart">♥</span>`}
    ${!b.it.live && html`<${Bt} n="reply" t=${12} dica="Responder citando" c="citar" onClick=${() => { u.cita = b.text; pinta(); focar() }} />`}</div>`
}
function Pergunta({ it, pos }) {
  const nao = ['Não', 'Cancelado', 'Sem resposta'].includes(it.answer)
  return html`<div class=${'balao dele ask ' + pos + (it.answer ? '' : ' aberta')}><div class="txt">${it.isQuestion ? it.title : html`<b>${it.title}</b>`}</div>
    ${!it.isQuestion && it.detail && html`<code class="det">${it.detail}</code>`}${!it.isQuestion && it.body && !it.answer && html`<${Codigo} t=${it.body} diff />`}
    ${it.answer && html`<span class=${'selo ' + (nao ? 'nao' : 'sim')}>${it.answer}</span>`}</div>`
}
function Cartao({ b, u }) {
  if (b.tipo === 'file') return html`<button class="cartao" title=${b.tool.detail} onClick=${() => verPasso(u, b.tool.id)}><span class="dot cheio"><${Ic} n="file-text" /></span><span><b>${T.base(b.tool.detail)}</b><small>${b.tool.toolName === 'Write' ? 'criado' : 'editado'}</small></span>
    <code>${b.add > 0 && html`<i class="ok">+${b.add}</i>`} ${b.del > 0 && html`<i class="lac">−${b.del}</i>`}</code></button>`
  let url
  try { url = new URL(b.url) } catch { return null }
  const pv = url.searchParams.get('theme_installation_id') || url.searchParams.get('preview_theme_id'), host = url.host.replace('www.', '')
  return html`<a class="cartao" href=${b.url} title=${b.url} onClick=${T.abrir}><span class="dot cheio"><${Ic} n=${pv ? 'eye' : 'globe'} /></span><span><b>${pv ? 'Prévia #' + pv : url.pathname.split('/').filter(Boolean).at(-1)?.replaceAll('-', ' ') || host}</b><small>${host} · abrir no navegador</small></span></a>`
}
function Grupo({ r, c, u }) {
  if (r.tipo === 'nota') return html`<div class="nota"><span>${r.it.text}</span></div>`
  if (r.tipo === 'passos') {
    const roda = r.tools.findLast(t => !t.finished)
    return html`<button class="passosLinha" onClick=${() => verPasso(u, r.tools.at(-1).id)}>${roda ? html`<${Roda} />` : html`<i class=${r.tools.some(t => t.isError) ? 'mal' : ''} />`}<span>${roda ? roda.title : T.resumo(r.tools)}</span> · <b>${r.tools.length === 1 ? 'ver passo' : `ver ${r.tools.length} passos`}</b></button>`
  }
  if (r.tipo === 'eu') {
    const i = c.items.indexOf(r.itens.at(-1)), lido = c.items.slice(i + 1).some(x => x.kind !== 'user' && x.kind !== 'note')
    return html`<div class="grupo eu">${r.itens.map((it, n) => {
      const fim = n === r.itens.length - 1, fila = it.queued && !lido
      return html`<div key=${it.id} class=${'balao meu' + (n ? '' : ' ini') + (fim ? ' fim' : '') + (fila ? ' fila' : '')}>${it.quote && html`<${Cita} t=${it.quote} />`}<div class="txt">${it.text}</div>
        ${(fim || fila) && html`<time>${T.hora(it.date)} ${fila ? html`<${Ic} n="clock" t=${10} />` : html`<span class=${lido ? 'lido' : ''}>✓✓</span>`}</time>`}</div>${fila && html`<small class="naFila">na fila, ele lê no próximo passo</small>`}`
    })}</div>`
  }
  const bs = r.bits.filter(b => b.tipo === 'text' || b.tipo === 'ask')
  return html`<div class="grupo dele"><span class="avatar mini"><${Rosto} c=${c} w=${17} /></span><div class="pilha">${r.bits.map(b => {
    const pos = (b === bs[0] ? 'ini ' : '') + (b === r.bits.at(-1) ? 'fim' : '')
    return b.tipo === 'text' ? html`<${Texto} key=${b.id} b=${b} pos=${pos} c=${c} u=${u} />` : b.tipo === 'ask' ? html`<${Pergunta} key=${b.id} it=${b.it} pos=${pos} />` : html`<${Cartao} key=${b.id} b=${b} u=${u} />`
  })}</div></div>`
}

// passos

const explicando = new Set(), falhou = new Set()
async function porque(c, it) {
  explicando.add(it.id); falhou.delete(it.id); pinta()
  if (!await chamar('explicar', c.id, it.id).catch(() => false)) falhou.add(it.id)
  explicando.delete(it.id); pinta()
}
function Passos({ c, u, fechar }) {
  const tools = c.items.filter(i => i.kind === 'tool'), ref = useRef()
  useLayoutEffect(() => { if (!u.foco) ref.current.scrollTop = 1e9 }, [tools.length])
  useEffect(() => {
    if (!u.foco) return
    ref.current.querySelector('.passo.foco')?.scrollIntoView({ block: 'center', behavior: 'smooth' })
    const t = setTimeout(() => { u.foco = null; pinta() }, 1600)
    return () => clearTimeout(t)
  }, [u.foco])
  return html`<section class="passos"><header><b>Passos</b><em>${tools.length}</em>${fechar && html`<${Bt} n="x" t=${12} dica="Fechar" c="cheio" onClick=${fechar} />`}</header><div class="rola" ref=${ref}>${tools.map(it => {
    const ab = u.abertos.has(it.id), corpo = it.body || it.result
    return html`<div key=${it.id} class=${'passo' + (u.foco === it.id ? ' foco' : '') + (ab || it.explicacao ? ' ab' : '')}>
      <button class="cab" onClick=${() => { if (corpo) { ab ? u.abertos.delete(it.id) : u.abertos.add(it.id); pinta() } }}><${Ic} n=${ICONE[it.toolName] || 'wrench'} t=${13} /><span><b>${it.title}</b>${it.detail && html`<code>${T.linha(it.detail)}</code>`}</span>${!it.finished ? html`<${Roda} />` : it.isError ? html`<span class="lac"><${Ic} n="x" t=${12} /></span>` : ''}</button>
      ${ab && html`<div class="dentro">${it.body && html`<${Codigo} t=${it.body} diff />`}${it.result && (it.isError || !['Edit', 'Write', 'TodoWrite'].includes(it.toolName)) && html`<${Codigo} t=${it.result.slice(0, 3000)} />`}</div>`}
      ${it.explicacao ? html`<div class="porque"><b><${Ic} n="graduation-cap" t=${13} /> Por quê?</b>${it.explicacao}</div>` : explicando.has(it.id) ? html`<div class="pq"><${Roda} /> Explicando…</div>` : it.finished && (ab || falhou.has(it.id)) ? html`<button class="pq pil" onClick=${() => porque(c, it)}><${Ic} n="circle-help" t=${12} /> ${falhou.has(it.id) ? 'Não deu, tentar de novo' : 'Por quê?'}</button>` : ''}</div>`
  })}</div></section>`
}

// campo de mensagem

const dit = { estado: 'parado', s: 0, nivel: 0, erro: '', conv: null }
async function ditar(c) {
  const u = ui(c.id)
  if (dit.estado === 'gravando') {
    if (dit.conv !== c.id) return
    clearInterval(dit.t)
    const { wav, segundos } = dit.parar()
    if (segundos < 1) { dit.estado = 'parado'; return pinta() } // toque sem querer
    dit.estado = 'transcrevendo'; pinta()
    const t = await chamar('transcrever', wav).catch(() => null)
    if (t) { u.texto += (u.texto && !/\s$/.test(u.texto) ? ' ' : '') + t; dit.estado = 'parado'; pinta(); return focar() }
    return erroDit(t === null ? 'Não consegui rodar o transcritor' : 'Não entendi o áudio')
  }
  if (dit.estado !== 'parado') return
  dit.estado = 'abrindo'; dit.conv = c.id; dit.s = 0
  try { dit.parar = await gravar(n => { dit.nivel = n; pinta() }) } catch (e) { return erroDit(e.name === 'NotAllowedError' ? (MAC ? 'Libera o microfone em Ajustes do Sistema > Privacidade' : 'Libera o microfone em Configurações do Windows > Privacidade') : 'Não achei o microfone') }
  dit.estado = 'gravando'
  const ini = Date.now()
  dit.t = setInterval(() => { dit.s = Math.floor((Date.now() - ini) / 1000); pinta() }, 250)
  pinta()
}
const erroDit = m => { dit.estado = 'erro'; dit.erro = m; pinta(); setTimeout(() => { dit.estado = 'parado'; pinta() }, 4000) }
const cancelaDit = () => { if (dit.estado === 'gravando') { clearInterval(dit.t); dit.parar(); dit.estado = 'parado'; pinta(); focar() } }

const BASE = ['compact', 'clear', 'model', 'cost', 'context', 'review', 'init']
function Campo({ c, u }) {
  const ref = useRef(), livre = c.state !== 'working' && c.state !== 'attention', vazio = !u.texto.trim()
  useLayoutEffect(() => { const t = ref.current; if (t) { t.style.height = 'auto'; t.style.height = Math.min(t.scrollHeight, 168) + 'px'; t.style.overflowY = t.scrollHeight > 168 ? 'auto' : 'hidden' } })
  const envia = () => { if (vazio) return; const t = u.texto, q = u.cita; u.texto = ''; u.cita = null; pinta(); chamar('enviar', c.id, t, q) }
  const q = /^\/\S*$/.test(u.texto) ? u.texto.slice(1).toLowerCase() : null
  const cmds = q === null ? [] : [...new Set([...BASE, ...c.commands])].filter(x => x.toLowerCase().startsWith(q) && x !== q).slice(0, 8)
  const sug = S.v.suggestReplies && livre && !u.texto ? c.replies : []
  const ask = c.items.find(i => i.kind === 'ask' && !i.answer && i.requestId)
  const tecla = e => {
    if (e.isComposing) return
    if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); envia() }
    else if (e.key === 'Tab' && !e.shiftKey && !e.ctrlKey && (cmds.length || sug.length)) { e.preventDefault(); u.texto = cmds.length ? `/${cmds[0]} ` : sug[0]; pinta() }
  }
  const usa = (e, r) => { if (T.delicada(r) || e.altKey) { u.texto = r; pinta(); focar() } else { const q = u.cita; u.cita = null; chamar('enviar', c.id, r, q) } }
  const meuDit = dit.estado !== 'parado' && dit.estado !== 'abrindo' && dit.conv === c.id
  return html`${ask ? html`<div class="rapidas">${ask.options.map((o, i) => html`<button class=${i ? '' : 'pri'} title=${o.detail || ''} onClick=${() => chamar('responder', c.id, ask.id, o.label)}>${o.label}</button>`)}</div>`
    : sug.length > 0 && html`<div class="rapidas sug">${sug.map((r, i) => html`<button title=${T.delicada(r) ? 'Põe no campo, Enter envia' : 'Enviar (Alt + clique pra editar antes)'} onClick=${e => usa(e, r)}>${r}${!i && html`<kbd>Tab</kbd>`}</button>`)}</div>`}
  <div class="compor">
    ${cmds.length > 0 && html`<div class="cmds">${cmds.map(x => html`<button onClick=${() => { u.texto = `/${x} `; pinta(); focar() }}>/${x}</button>`)}</div>`}
    ${u.cita && html`<div class="citando"><${Cita} t=${u.cita} nome=${'Respondendo ao ' + sushi(c.sushiId).nome} /><${Bt} n="x" t=${12} dica="Tirar citação" c="cheio" onClick=${() => { u.cita = null; pinta() }} /></div>`}
    <div class="campo">${meuDit ? html`<div class="faixa">${dit.estado === 'gravando' ? html`<i class="rec" /><code>${Math.floor(dit.s / 60)}:${String(dit.s % 60).padStart(2, '0')}</code><span>Gravando… clica no ■ pra transcrever</span><button onClick=${cancelaDit}>Cancelar</button>` : dit.estado === 'transcrevendo' ? html`<${Roda} /><span>Transcrevendo…</span>` : html`<span class="amb"><${Ic} n="circle-alert" /></span><span>${dit.erro}</span>`}</div>`
      : html`<textarea ref=${ref} rows="1" placeholder=${'Mensagem pro ' + sushi(c.sushiId).nome} value=${u.texto} onInput=${e => { u.texto = e.target.value; pinta() }} onKeyDown=${tecla} />
        <${Bt} n="paperclip" dica="Anexar" onClick=${e => deBotao(e, [false, true].map(p => ({ t: p ? 'Pasta' : 'Arquivos', f: async () => { const l = await chamar('anexar', c.id, p); if (l.length) anexa(u, l) } })))} />`}
      <${Bt} n=${meuDit && dit.estado === 'gravando' ? 'square' : 'mic'} dica="Gravar áudio (Ctrl+Shift+A)" c=${meuDit && dit.estado === 'gravando' ? 'grava' : ''} style=${{ '--n': dit.nivel }} disabled=${dit.estado === 'transcrevendo'} onClick=${() => ditar(c)} />
      ${!livre && vazio ? html`<${Bt} n="square" dica="Parar (Esc)" c="cheio" onClick=${() => chamar('interromper', c.id)} />` : html`<${Bt} n="arrow-up" dica="Enviar (Enter)" c=${vazio ? 'cheio' : 'pri'} onClick=${envia} />`}</div></div>`
}

// conversa aberta

const NIVEIS = { low: 'Baixo', medium: 'Médio', high: 'Alto', xhigh: 'Muito alto', max: 'Máximo' }
const modelo = m => m ? m.replace('claude-', '').replace(/\[.*\]/, '').replace(/-/g, ' ').replace(/(\d) (\d)\b/g, '$1.$2').replace(/\b[a-z]/g, x => x.toUpperCase()) : ''

function Conversa({ c, tile, fechar }) {
  const u = ui(c.id), ref = useRef(), fim = useRef(true), [larg, setLarg] = useState(9999), caixa = useRef()
  const dias = useMemo(() => T.montar(c.items), [c.items]), total = dias.reduce((a, d) => a + d.rows.length, 0), vis = T.ultimas(dias, u.linhas)
  const tools = c.items.some(i => i.kind === 'tool'), ult = c.items.at(-1)
  const digitando = c.state === 'working' && !(ult?.kind === 'text' && ult.live && ult.text)
  const minhas = c.items.filter(i => i.kind === 'user').length
  useEffect(() => { const o = new ResizeObserver(([e]) => setLarg(e.contentRect.width)); o.observe(caixa.current); return () => o.disconnect() }, [])
  // segue o fim só se já estava no fim (ou se fui eu que mandei)
  useLayoutEffect(() => { fim.current = true }, [minhas])
  useLayoutEffect(() => { const r = ref.current; if (fim.current) r.scrollTop = r.scrollHeight })
  const antigas = () => { const r = ref.current, h = r.scrollHeight, t = r.scrollTop; fim.current = false; u.linhas += 60; pinta(); setTimeout(() => { r.scrollTop = r.scrollHeight - h + t }, 40) }
  const st = c.state === 'attention' ? ['lac', 'esperando você'] : c.rodando ? ['ok', 'online'] : ['', 'pronto pra conversar']
  const passos = tools && (tile ? u.mostra : S.v.showSteps) && larg >= 720
  const i = c.title.indexOf(' · ')
  return html`<main class=${'conv' + (tile ? ' mini' : '')} onDragOver=${e => e.preventDefault()} onDrop=${e => { e.preventDefault(); const f = [...e.dataTransfer.files].map(caminho).filter(Boolean); if (f.length) anexa(u, f) }}>
    <header onContextMenu=${e => abreMenu(e, menuConv(c))}><${Avatar} c=${c} t=${tile ? 30 : 40} />
      ${S.renomeando === c.id ? html`<div class="tit"><input class="nome" defaultValue=${c.title} ref=${e => { if (e && !e.ja) { e.ja = 1; setTimeout(() => { e.value = c.title; e.focus(); e.select() }, 60) } }} onKeyDown=${e => { if (e.key === 'Enter') e.target.blur(); if (e.key === 'Escape') { e.stopPropagation(); muda({ renomeando: null }) } }} onBlur=${e => { const v = e.target.value.trim(); if (S.renomeando !== c.id) return; muda({ renomeando: null }); if (v && v !== c.title) chamar('renomear', c.id, v) }} /></div>`
      : tile ? html`<div class="tit">${i > 0 && html`<small>${c.title.slice(0, i)}</small>`}<b>${i > 0 ? c.title[i + 3].toUpperCase() + c.title.slice(i + 4) : c.title}</b></div>
        ${c.state === 'working' ? html`<span class="estado"><${Verbo} id=${c.id} /></span>` : c.state === 'attention' ? html`<span class="estado att"><${Ic} n="hand" t=${12} /> precisa de você</span>` : c.state === 'done' ? html`<span class="estado fim"><${Ic} n="check" t=${12} /> terminou</span>` : ''}`
      : html`<div class="tit"><b>${c.title}</b><span>${c.state === 'working' ? html`<span class="amb digi">digitando…</span>` : html`<span class=${st[0]}>${st[1]}</span><span title=${c.cwd}>${c.items.length ? ' · ' + c.pasta : ''}${c.model ? ' · ' + modelo(c.model) : ''}</span>`}</span></div>`}
      ${!c.items.length && html`<button class="chip" title=${c.cwd} onClick=${() => chamar('pasta', c.id)}><${Ic} n="folder" t=${13} /> ${c.pasta}</button>`}
      ${(!tile || !c.items.length) && html`<button class="chip" title="Nível de raciocínio" onClick=${e => deBotao(e, [...Object.entries(NIVEIS).map(([k, t]) => ({ t, ok: (c.effort || 'medium') === k, f: () => chamar('raciocinio', c.id, k) })), '-', { info: 'Vale a partir da próxima mensagem' }])}>Raciocínio ${NIVEIS[c.effort || 'medium'].toLowerCase()}</button>`}
      ${fechar && html`<${Bt} n="panel-right" dica="Passos" c="cheio" onClick=${() => { u.mostra = !u.mostra; pinta() }} /><${Bt} n="x" dica="Fechar (Esc)" c="cheio" onClick=${fechar} />`}
      ${!tile && tools && html`<${Bt} n="panel-right" dica=${S.v.showSteps ? 'Esconder passos' : 'Mostrar passos'} c=${'cheio' + (S.v.showSteps ? ' lac' : '')} onClick=${() => ajusta({ showSteps: !S.v.showSteps })} />`}</header>
    <div class="meio" ref=${caixa}><div class="coluna" style=${{ backgroundImage: papel(c.sushiId, escuro(S.v)) }}>
      <div class="msgs" ref=${ref} onScroll=${e => { const r = e.currentTarget; fim.current = r.scrollHeight - r.scrollTop - r.clientHeight < 100 }}>
        ${!c.items.length && html`<div class="vazio"><${Sushi} id=${c.sushiId} w=${70} /><b>Oi! Eu sou o ${sushi(c.sushiId).nome}.</b><p>Vou trabalhar na pasta ${c.pasta}. Clica nela ali em cima pra trocar antes de começar.</p></div>`}
        ${total > u.linhas && html`<button class="pil antigas" onClick=${antigas}>Ver mensagens anteriores</button>`}
        ${vis.map(d => html`<section key=${d.dia}><div class="dia"><span>${T.diaNome(d.dia)}</span></div>${d.rows.map(r => html`<${Grupo} key=${r.id} r=${r} c=${c} u=${u} />`)}</section>`)}
        ${digitando && html`<div class="grupo dele"><span class="avatar mini"><${Sushi} id=${c.sushiId} w=${17} anima="trab" /></span><div class="balao dele ini fim pontos"><i /><i /><i /></div></div>`}</div>
      <${Falta} c=${c} /><${Campo} c=${c} u=${u} /></div>
      ${passos && html`<${Passos} c=${c} u=${u} fechar=${tile && (() => { u.mostra = false; pinta() })} />`}</div></main>`
}

// bolhas (porte da CentralView): uma bolha = uma conversa; quem precisa de você desce pra perto do campo

const ESTADO = { precisa: 'Precisa de ti', andando: 'Andando', esperando: 'Esperando', pronto: 'Pronto' }
const DIAM = { precisa: 124, andando: 104, esperando: 94, pronto: 80 }
/** número fixo de 0 a 1 tirado do id: cada bolha tem seu cantinho e seu ritmo */
const sorte = (id, n) => { let h = 2166136261 ^ (n * 7919); for (const c of id) h = Math.imul(h ^ c.charCodeAt(0), 16777619); return ((h >>> 8) % 1000) / 999 }
const chama = c => c.estadoC === 'precisa' || (c.estadoC === 'pronto' && c.unread)
const abre = id => { S.trilha = false; muda({ historico: false, sobre: null }); seleciona(id); focar() }
const fecha = () => { S.sel = null; chamar('selecionar', null); pinta() }

function espalha(b, W, H) {
  const r = new Map(), n = b.length
  if (!n) return r
  const cols = Math.min(n, Math.max(1, Math.min(Math.floor(W / 170), Math.ceil(Math.sqrt(n * W / H))))), linhas = Math.ceil(n / cols)
  const cw = Math.min(W / cols, 260), ch = Math.min(H / linhas, 250), topo = (H - ch * linhas) / 2
  b.forEach((c, i) => {
    const l = Math.floor(i / cols), na = Math.min(cols, n - l * cols), esq = (W - cw * na) / 2
    const onda = linhas === 1 || cols > 1 ? (i % 2 ? 1 : -1) * Math.min(ch * .1, 22) : 0
    r.set(c.id, [esq + cw * (i % cols + .5) + (sorte(c.id, 1) * 2 - 1) * (Math.max(cw - 160, 0) / 2 + 10), topo + ch * (l + .5) + (sorte(c.id, 2) * 2 - 1) * (Math.max(ch - 185, 0) / 2 + 8) + onda])
  })
  // o sorteio deixa solto, mas o conjunto fica sempre no meio da janela
  const xs = [...r.values()].map(p => p[0]), ys = [...r.values()].map(p => p[1]), dx = W / 2 - (Math.min(...xs) + Math.max(...xs)) / 2, dy = H / 2 - (Math.min(...ys) + Math.max(...ys)) / 2
  for (const p of r.values()) { p[0] += dx; p[1] += dy }
  return r
}
function lugares(b, W, H) {
  const perto = b.filter(chama)
  if (!perto.length) return espalha(b, W, H)
  const cols = Math.max(1, Math.min(perto.length, Math.floor(W / 240))), linhas = Math.ceil(perto.length / cols), resto = b.filter(c => !chama(c))
  const ch = Math.min(220, H / (linhas + (resto.length ? 1 : 0))), cw = Math.min(W / cols, 250)
  const r = espalha(resto, W, Math.max(H - ch * linhas, 1))
  perto.forEach((c, i) => { const l = Math.floor(i / cols), na = Math.min(cols, perto.length - l * cols); r.set(c.id, [(W - cw * na) / 2 + cw * (i % cols + .5), H - ch * (linhas - l - .5) - 12]) })
  return r
}

let esperaHover
function passou(c, dentro) {
  clearTimeout(esperaHover)
  if (!dentro) { if (S.sobre === c.id) muda({ sobre: null }); return }
  esperaHover = setTimeout(() => { muda({ sobre: c.id }); chamar('resumir', c.id) }, 450)
}

const fala = c => c.state === 'working' ? 'digitando…' : c.estadoC === 'precisa' ? c.falta?.length ? 'Posso mandar?' : c.respondeu ? 'Responderam' : 'Preciso de ti'
  : c.estadoC === 'andando' ? 'Fazendo…' : c.estadoC === 'esperando' ? 'Esperando' : c.unread ? 'Terminei' : ''

function Bolha({ c, escala, parada, x, y }) {
  const m = marca(c.title), d = DIAM[c.estadoC] * escala, f = fala(c), i = c.title.indexOf(' · ')
  const ask = c.items.find(a => a.kind === 'ask' && !a.answer && a.requestId)
  const liberar = ask && !ask.isQuestion && !c.falta?.length && !ask.toolName?.includes('__enviar_')
  const resp = o => chamar('responder', c.id, ask.id, o)
  const p = paleta(escuro(S.v), c.sushiId)
  return html`<div class="bolhaLugar" style=${{ left: x + 'px', top: y + 'px' }}>
    <div class=${'bolha' + (parada || chama(c) ? '' : ' boia') + (c.estadoC === 'precisa' ? ' chama' : '')} style=${{ '--cor': m?.cor || p['--lacca'], animationDuration: 3.2 + sorte(c.id, 3) * 2.4 + 's', animationDelay: -sorte(c.id, 4) * 4 + 's' }}
      onMouseEnter=${() => passou(c, true)} onMouseLeave=${() => passou(c, false)} onContextMenu=${e => abreMenu(e, menuConv(c))}>
      <button class="bolhaBt" aria-label=${c.title + ', ' + ESTADO[c.estadoC]} onClick=${() => { passou(c, false); abre(c.id) }}>
        ${f && html`<span class="fala">${f}</span>`}
        <span class="rosto" style=${{ width: d + 'px', height: d + 'px' }}>${m?.logo ? html`<img src=${m.logo} alt=${m.nome} />` : html`<${Sushi} id=${c.sushiId} w=${d * .62} anima=${c.state === 'working' ? 'trab' : ''} />`}</span>
        <b>${i > 0 ? c.title.slice(0, i) : m?.nome || c.title}</b><small>${c.demanda}</small></button>
      ${liberar && html`<div class="liberar">${ask.detail && html`<small title=${ask.detail}>${T.linha(ask.detail)}</small>`}<div>
        <button class="pil pri" onClick=${() => resp('Pode')}>Liberar</button>${ask.suggestions?.length > 0 && html`<button class="pil" onClick=${() => resp('Sempre pode')}>Sempre</button>`}<button class="pil" onClick=${() => resp('Não')}>Não</button></div></div>`}
    </div></div>`
}

/** em cima do campo da conversa: mensagem de WhatsApp esperando teu ok, ou resposta que chegou */
function Falta({ c }) {
  const rs = c.falta || []
  if (rs.length) {
    return html`<div class="falta">${c.disse && html`<p title=${c.disse}>${c.disse}</p>`}
      ${rs.map((r, i) => html`<label key=${r.id}><small>${i === 0 ? 'Mensagem pra ' + r.nome : r.jid === rs[0].jid ? 'Depois do ok' : 'Também pra ' + r.nome}</small>
        <textarea rows=${Math.min(8, (S.edicao[r.id] ?? r.texto).split('\n').length + Math.floor((S.edicao[r.id] ?? r.texto).length / 70))} value=${S.edicao[r.id] ?? r.texto} onInput=${e => { S.edicao[r.id] = e.target.value; pinta() }} /></label>`)}
      <div><button class="pil pri" onClick=${() => { const e = {}; for (const r of rs) if (S.edicao[r.id] !== undefined) { e[r.id] = S.edicao[r.id]; delete S.edicao[r.id] } chamar('podeMandar', c.id, e) }}>Pode mandar</button></div></div>`
  }
  const r = c.respondeu
  if (!r) return null
  return html`<div class="falta"><small>${r.nome} respondeu</small><p>${r.texto}</p><div><button class="pil pri" title="O agente lê a resposta e segue" onClick=${() => chamar('continuar', c.id)}>Continuar</button></div></div>`
}

function Recado() {
  const u = S.central.msgs.at(-1)
  return html`<button class="recado" onClick=${() => muda({ historico: !S.historico })}>${S.central.pensando && html`<${Roda} />`}
    <span>${S.central.pensando ? 'Separando…' : u ? (u.eu ? 'Tu: ' : '') + T.linha(u.texto) : 'Pede o que precisar que eu separo'}</span><${Ic} n=${S.historico ? 'chevron-down' : 'chevron-right'} t=${12} /></button>`
}
function Historico() {
  const r = useRef()
  useLayoutEffect(() => { r.current.scrollTop = 1e9 }, [S.central.msgs.length])
  return html`<div class="historico" ref=${r}>${S.central.msgs.map(m => {
    if (m.eu) return html`<div class="cm eu" key=${m.id}>${m.texto}</div>`
    const c = m.conv && S.convs.get(m.conv)
    if (!m.conv) return html`<div class="cm" key=${m.id}>${m.texto}</div>`
    const recente = c && m.pedido && !m.mexeu && Date.now() - m.data < 6e5
    const irma = recente && m.novo && c.title.includes(' · ') && lista().some(x => x.id !== c.id && x.title.split(' · ')[0].toLowerCase() === c.title.split(' · ')[0].toLowerCase())
    return html`<div class="cm linhaC" key=${m.id}>${c && html`<${Avatar} c=${{ ...c, state: 'idle', unread: false }} t=${22} />`}<button onClick=${() => c && abre(c.id)}>${m.texto}</button>
      ${irma && html`<button class="acao" title="Passar esse pedido pro agente que já cuida desse cliente" onClick=${() => chamar('juntar', m.id)}>Juntar</button>`}
      ${recente && m.novo === false && html`<button class="acao" title="Abrir outro agente só pra esse pedido" onClick=${() => chamar('separar', m.id)}>Separar</button>`}</div>`
  })}${!S.central.msgs.length && html`<p class="nada">Nada por aqui ainda</p>`}</div>`
}

async function pede() {
  const u = ui('central'), t = u.texto
  if (!t.trim() || S.central.pensando) return
  u.texto = ''; pinta()
  if (!await chamar('pedir', t).catch(() => false) && !u.texto) { u.texto = t; pinta() }
}
function CampoCentral() {
  const u = ui('central'), ref = useRef(), meu = dit.estado !== 'parado' && dit.estado !== 'abrindo' && dit.conv === 'central'
  useLayoutEffect(() => { const t = ref.current; if (t) { t.style.height = 'auto'; t.style.height = Math.min(t.scrollHeight, 168) + 'px' } })
  return html`<div class="campo centralCampo">${meu ? html`<div class="faixa"><span>${dit.estado === 'gravando' ? `Gravando ${dit.s}s, toca no ■ pra parar` : dit.estado === 'transcrevendo' ? 'Transcrevendo…' : dit.erro}</span></div>`
    : html`<textarea ref=${ref} rows="1" placeholder="Pede aqui, de qualquer cliente" value=${u.texto} onInput=${e => { u.texto = e.target.value; pinta() }} onKeyDown=${e => { if (!e.isComposing && e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); pede() } }} />`}
    <${Bt} n=${meu && dit.estado === 'gravando' ? 'square' : 'mic'} dica="Gravar áudio" c=${meu && dit.estado === 'gravando' ? 'grava' : ''} disabled=${dit.estado === 'transcrevendo'} onClick=${() => ditar({ id: 'central' })} />
    <${Bt} n="arrow-up" dica="Enviar (Enter)" c=${!u.texto.trim() || S.central.pensando ? 'cheio' : 'pri'} onClick=${pede} /></div>`
}

const menuGeral = () => [
  { t: 'Nova conversa', k: 'Ctrl+N', f: nova }, '-',
  { t: S.zap?.conectado ? 'WhatsApp conectado' : 'Conectar WhatsApp', ok: S.zap?.conectado, f: abreZap },
  { t: 'Arquivadas', f: verArquivo }, { t: 'Trilha de aprendizado', k: 'Ctrl+Shift+L', f: () => muda({ trilha: true, sel: null }) },
  { t: 'Terminal', k: 'Ctrl+Shift+T', f: () => mandar('pty:abrir', { tipo: 'shell' }) },
  { t: escuro(S.v) ? 'Modo claro' : 'Modo escuro', k: 'Ctrl+Shift+D', f: alternaModo }, { t: 'Ajustes', k: 'Ctrl+,', f: () => muda({ ajustes: true }) }, '-',
  { t: 'Subir no live sozinho depois do ok do cliente', ok: S.v.sobeSozinho, f: () => ajusta({ sobeSozinho: !S.v.sobeSozinho }) },
  { t: 'Limpar o chat da Central', f: () => chamar('limparCentral') }]

function Bolhas() {
  const ref = useRef(), [[W, H], setTam] = useState([1000, 600])
  useLayoutEffect(() => { const o = new ResizeObserver(([e]) => setTam([e.contentRect.width, e.contentRect.height])); o.observe(ref.current); return () => o.disconnect() }, [])
  // na ordem de criação; quando lota, as feitas saem primeiro
  let l = S.ordem.map(id => S.convs.get(id)).filter(c => c && c.items.length && c.estadoC)
  const AW = Math.min(W, 1180), AH = Math.max(H - 142, 200), cabem = Math.max(Math.floor(AW / 170) * Math.floor(AH / 180), 4)
  const peso = Object.keys(ESTADO)
  if (l.length > cabem) { const fica = new Set([...l].sort((a, b) => peso.indexOf(a.estadoC) - peso.indexOf(b.estadoC) || b.updated - a.updated).slice(0, cabem)); l = l.filter(c => fica.has(c)) }
  const pos = lugares(l, AW, AH), escala = Math.min(1, Math.max(.7, Math.sqrt(AW * AH / Math.max(l.length, 1)) / 210)), dx = (W - AW) / 2
  const c = atual(), sobre = !c && l.find(x => x.id === S.sobre)
  return html`<div class="bolhas" ref=${ref}>
    ${!l.length && html`<p class="nada vazioBolhas">Os agentes aparecem aqui em bolhas</p>`}
    ${l.map(x => { const [px, py] = pos.get(x.id) || [0, 0]; return html`<${Bolha} key=${x.id} c=${x} escala=${escala} parada=${!!c} x=${dx + px} y=${py + 24} />` })}
    ${sobre && (() => { const [px, py] = pos.get(sobre.id), x = Math.min(Math.max(dx + px, 162), W - 162), baixo = py + 24 < H / 2, d = DIAM[sobre.estadoC] * escala
      return html`<div class="resumo" style=${{ left: x + 'px', top: py + 24 + (baixo ? 1 : -1) * (d / 2 + (baixo ? 58 : 48)) + 'px', transform: `translate(-50%, ${baixo ? '0' : '-100%'})` }}>
        <header><b>${sobre.title}</b><em class=${sobre.estadoC}>${ESTADO[sobre.estadoC]}</em></header><p>${sobre.resumo || 'Resumindo…'}</p>
        ${sobre.linhas?.length > 1 && sobre.linhas.slice(0, 4).map(a => html`<small><i class=${a.estado} />${a.texto ? a.demanda + ': ' + a.texto : a.demanda}</small>`)}</div>` })()}
    <div class="rodape">${S.historico && html`<${Historico} />`}<${Recado} /><${CampoCentral} /></div>
    ${c && html`<div class="veu" onMouseDown=${fecha} /><div class="cartaoConv" key=${c.id} style=${paleta(escuro(S.v), c.sushiId)}><${Conversa} c=${c} tile fechar=${fecha} /></div>`}
    ${S.desfazer && html`<div class="desfazer"><span class="ok"><${Ic} n="circle-check" /></span><span>${S.desfazer.title} arquivada</span><button onClick=${() => chamar('desfazer')}>Desfazer</button></div>`}
  </div>`
}

// WhatsApp de quem está usando: QR próprio
async function abreZap() { muda({ zapAberto: true, zap: await chamar('zapEstado') }) }
function Zap() {
  const z = S.zap || {}
  useEffect(() => { const t = setInterval(async () => muda({ zap: await chamar('zapEstado') }), 2000); return () => clearInterval(t) }, [])
  return html`<div class="fundoModal" onMouseDown=${e => { if (e.target === e.currentTarget) muda({ zapAberto: false }) }}><div class="modal zapModal" role="dialog" aria-label="WhatsApp"><header><h1>WhatsApp</h1><${Bt} n="x" dica="Fechar (Esc)" c="cheio" onClick=${() => muda({ zapAberto: false })} /></header><div class="rola">
    ${z.conectado ? html`<p><b>Conectado</b>${z.numero ? ' no número ' + z.numero : ''}.</p><p>As conversas do Bento leem o teu WhatsApp e preparam rascunhos. Nada é enviado sem tu tocar em <b>Pode mandar</b>.</p>`
      : z.ligado ? html`${z.qr ? html`<img class="qr" src=${z.qr} alt="QR do WhatsApp" />` : html`<p><${Roda} /> Gerando o QR…</p>`}<p>No celular: <b>WhatsApp → Aparelhos conectados → Conectar aparelho</b> e aponta pra cá.</p>`
      : html`<p>Conecta o teu WhatsApp pro Bento ler as conversas, preparar respostas e avisar quando responderem. As mensagens ficam salvas só neste computador, e o Claude lê o que precisar pra fazer o pedido.</p><p>A conexão usa uma biblioteca não oficial, como outros apps de terceiros: o WhatsApp pode desconectar ou restringir o número.</p>`}
    ${z.aviso && html`<p class="lac">${z.aviso}</p>`}
    <div>${z.ligado ? html`<button class="pil" onClick=${async () => muda({ zap: await chamar('zapDesconectar') })}>Desconectar</button>` : html`<button class="pil pri" onClick=${async () => muda({ zap: await chamar('zapConectar') })}>Conectar</button>`}</div></div></div></div>`
}

// trilha

const nivel = n => n >= 10 ? ['manjo', 3, 'var(--ok)'] : n >= 3 ? ['pratiquei', 2, 'var(--amber)'] : ['vi', 1, 'var(--mute)']
const abertosTr = new Set()
function Trilha() {
  const [ls, setLs] = useState([])
  useEffect(() => { const f = () => chamar('licoes').then(setLs); f(); ouvir('licoes', f) }, [])
  const m = new Map(), cats = new Map()
  for (const l of ls) for (const c of l.conceitos) {
    const k = c.categoria + '/' + c.nome.toLowerCase()
    if (!m.has(k)) m.set(k, { k, nome: c.nome, cat: c.categoria, ex: new Set(), datas: [], pastas: new Set() })
    const t = m.get(k); t.ex.add(c.explicacao); t.datas.push(l.date); t.pastas.add(l.pasta)
  }
  for (const c of m.values()) { c.datas.sort(); cats.set(c.cat, [...(cats.get(c.cat) || []), c]) }
  const soma = i => i.reduce((a, c) => a + c.datas.length, 0), d0 = d => new Date(d).setHours(0, 0, 0, 0)
  const rev = [...m.values()].filter(c => [1, 3, 7].includes(Math.round((d0(Date.now()) - d0(c.datas[0])) / 864e5))).slice(0, 3)
  return html`<main class="trilha"><header><h1>Trilha</h1><span>o que tu aprendeu fazendo</span><i class="mola" />${ls.length > 0 && html`<em><b>${ls.length}</b> conversas</em><em><b>${m.size}</b> conceitos</em>`}</header>
    ${!ls.length ? html`<div class="vazio"><${Ic} n="graduation-cap" t=${34} /><b>Ainda nada por aqui</b><p>Quando tu arquiva uma conversa com passos, o Bento resume o que rolou e os conceitos aparecem aqui. Nos passos, clica em "Por quê?".</p></div>` : html`<div class="rola">
      ${rev.length > 0 && html`<h2><${Ic} n="rotate-cw" /> Revisar hoje</h2><div class="cards">${rev.map(c => html`<div class="card"><small class="lac">${c.cat.toUpperCase()}</small><b>${c.nome}</b><p>${[...c.ex].at(-1)}</p><small>visto ${T.relativo(c.datas[0])}</small></div>`)}</div>`}
      <h2><${Ic} n="layout-grid" /> Por assunto</h2><div class="cards">${[...cats].sort((a, b) => soma(b[1]) - soma(a[1])).map(([nome, itens]) => { const [t, p, cor] = nivel(soma(itens)); return html`<div class="card"><div class="topo"><b>${nome}</b><span class="nivel" style=${{ color: cor }}>${[0, 1, 2].map(i => html`<i style=${{ background: i < p ? cor : 'var(--line)' }} />`)}${t}</span></div>
        ${itens.sort((a, b) => b.datas.length - a.datas.length).slice(0, 8).map(c => { const ab = abertosTr.has(c.k); return html`<button class=${'conceito' + (ab ? ' ab' : '')} onClick=${() => { ab ? abertosTr.delete(c.k) : abertosTr.add(c.k); setLs([...ls]) }}><div>${c.nome}<small>${c.datas.length}×</small></div>${ab && html`<p>${[...c.ex].slice(0, 3).join('\n')}</p><small>em ${[...c.pastas].slice(0, 4).join(', ')} · último ${T.relativo(c.datas.at(-1))}</small>`}</button>` })}${itens.length > 8 && html`<small>+${itens.length - 8} conceitos</small>`}</div>` })}</div>
      <h2><${Ic} n="clock" /> Últimas conversas</h2>${ls.slice(0, 12).map(l => html`<div class="card"><div class="topo"><b>${l.titulo}</b><small>${T.relativo(l.date)}</small></div><p>${l.resumo}</p><div class="tags">${l.conceitos.map(c => html`<span>${c.nome}</span>`)}</div>${l.comando && html`<pre>${l.comando}</pre>`}</div>`)}</div>`}</main>`
}

// ajustes

function alternaModo() { const d = !escuro(S.v); ajusta({ darkMode: d, mode: d ? 'dark' : 'light' }) }
const Chave = ({ k, t, d }) => html`<label class="chave"><span>${t}${d && html`<small>${d}</small>`}</span><input type="checkbox" role="switch" checked=${S.v[k]} onChange=${e => ajusta({ [k]: e.target.checked })} /></label>`
const Seg = ({ v, op, f }) => html`<div class="seg">${op.map(([k, t]) => html`<button class=${k === v ? 'on' : ''} onClick=${() => f(k)}>${t}</button>`)}</div>`
const Regua = ({ k, t, min, max, p = 1, f = x => x, fim }) => html`<label class="regua"><span>${t}</span><input type="range" min=${min} max=${max} step=${p} value=${S.v[k]} onInput=${e => ajusta({ [k]: +e.target.value })} onChange=${fim} /><code>${f(S.v[k])}</code></label>`
const SONS = [['Fofos', { bolha: 'Bolha', miau: 'Miau', caixinha: 'Caixinha', kalimba: 'Kalimba', passarinho: 'Passarinho', pop: 'Pop', sininho: 'Sininho', yay: 'Yay' }], ['8-bit', { levelup: 'Level up', xp: 'XP', pling: 'Bloco de nota', bau: 'Baú' }]]
function Ajustes() {
  const [ver, setVer] = useState(null), v = S.v
  useEffect(() => { chamar('versoes').then(setVer) }, [])
  return html`<div class="fundoModal" onMouseDown=${e => { if (e.target === e.currentTarget) muda({ ajustes: false }) }}><div class="modal" role="dialog" aria-label="Ajustes"><header><h1>Ajustes</h1><${Bt} n="x" dica="Fechar (Esc)" c="cheio" onClick=${() => muda({ ajustes: false })} /></header><div class="rola">
    <h2>Claude</h2><div class="card">
      <${Chave} k="skipPermissions" t="Sempre aceitar permissões" d="O Claude roda comandos e edita arquivos sem perguntar. Vale a partir da próxima conversa." />
      <${Chave} k="chrome" t="Conectar ao Chrome" d="Precisa do Google Chrome com a extensão do Claude." /><${Chave} k="suggestReplies" t="Sugerir respostas quando o Claude terminar" />
      <div class="chave"><span>Conta do Claude<small>${S.login ? 'Conectada' : 'Falta entrar'}</small></span><button class="pil" onClick=${() => mandar('pty:abrir', { tipo: 'login' })}>${S.login ? 'Trocar conta' : 'Entrar'}</button></div>
      <div class="chave"><span>Claude Code ${ver?.claude || ''}<small>${!ver ? 'Lendo…' : ver.doPacote ? 'Veio com o Bento. Atualizar baixa a versão nova, que depois se atualiza sozinha.' : 'Instalado no PC, se atualiza sozinho.'}</small></span>${ver?.doPacote && html`<button class="pil" onClick=${() => mandar('pty:abrir', { tipo: 'atualizar' })}>Atualizar</button>`}</div></div>
    <h2>Avisos e sons</h2><div class="card"><${Chave} k="notifyBanner" t="Aviso na tela quando uma conversa terminar ou chamar você" /><${Chave} k="messageSounds" t="Som ao enviar e receber mensagem" /><${Chave} k="finishSound" t="Tocar um som quando o Claude terminar" />
      ${v.finishSound && SONS.map(([t, l]) => html`<small>${t}</small><div class="sons">${Object.entries(l).map(([k, n]) => html`<button class=${'pil' + (v.finishSoundName === k ? ' pri' : '')} onClick=${() => { ajusta({ finishSoundName: k }); tocar(k, S.v) }}>${n}</button>`)}</div>`)}
      <${Regua} k="soundVolume" t="Volume" min=".1" max="1" p=".05" f=${x => Math.round(x * 100) + '%'} fim=${() => tocar('fim', S.v)} /></div>
    <h2>Aparência</h2><div class="card"><div class="chave"><span>Modo</span><${Seg} v=${v.darkMode === null ? v.mode : v.darkMode ? 'dark' : 'light'} op=${[['system', 'Sistema'], ['light', 'Claro'], ['dark', 'Escuro']]} f=${k => ajusta({ mode: k, darkMode: null })} /></div><${Regua} k="chatZoom" t="Tamanho do chat" min=".7" max="2" p=".1" f=${x => Math.round(x * 100) + '%'} /></div>
    <h2>Terminal</h2><div class="card"><div class="temas">${Object.entries(TEMAS).map(([k, t]) => { const p = t[(v.darkMode ?? t.fixo ?? escuro(v)) ? 'escuro' : 'claro']; return html`<button class=${v.themeId === k ? 'on' : ''} onClick=${() => ajusta({ themeId: k })}><span style=${{ background: p.bg, color: p.fg }}>>_ ${[1, 2, 3, 4].map(i => html`<i style=${{ background: '#' + p.ansi[i] }} />`)}</span>${t.nome}</button>` })}</div>
      <div class="chave"><span>Fonte</span><select value=${v.fontFamily} onChange=${e => ajusta({ fontFamily: e.target.value })}>${['Cascadia Mono', 'Cascadia Code', 'Consolas', 'Departure Mono', 'Monocraft', 'JetBrains Mono'].map(f => html`<option value=${f}>${f}</option>`)}</select></div>
      <${Regua} k="fontSize" t="Tamanho" min="8" max="32" f=${x => x + ' px'} /><${Regua} k="padding" t="Margem" min="0" max="28" f=${x => x + ' px'} />
      <div class="chave"><span>Cursor</span><${Seg} v=${v.cursor} op=${[['block', 'Bloco'], ['bar', 'Barra'], ['underline', 'Sublinhado']]} f=${k => ajusta({ cursor: k })} /></div><${Chave} k="cursorBlink" t="Piscar" /></div>
    <h2>Clientes</h2><div class="card"><div class="chave"><span>Logos e cores<small>${S.clientes.length ? S.clientes.length + ' cadastrados' : 'Escolhe o arquivo clientes.json'}</small></span><button class="pil" onClick=${async () => { const l = await chamar('importarClientes'); if (l) muda({ clientes: l }); else if (l === false) toast('Esse arquivo não é a lista de clientes') }}>Importar</button></div></div>
    <h2>Ajuda</h2><div class="card"><div class="chave"><span>Tutorial<small>O passo a passo que aparece na primeira vez</small></span><button class="pil" onClick=${() => muda({ ajustes: false, tutorial: true, tutPasso: 0 })}>Ver tutorial</button></div></div>
    <p class="versao">Bento ${ver?.app || ''}</p></div></div></div>`
}

// tutorial da primeira vez

const K = (...ks) => html`${ks.map(k => html`<kbd class="tk">${k}</kbd>`)}`
const atalho = s => MAC ? K(...tecla(s).split('')) : K(...s.split('+'))
const TUT = [
  { t: 'Oi! Esse é o Bento', p: () => html`Aqui tu conversa com o Claude como se fosse no WhatsApp: pede, ele faz no teu computador e te responde. Na primeira vez ele pede pra tu entrar com a tua conta do Claude.`, i: () => html`<${Sushi} id="onigiri" w=${96} anima="pula" />` },
  { t: 'Cada pedido, uma conversa', p: () => html`Clica no <b>+</b> ou aperta ${atalho('Ctrl+N')} e escreve o que precisa. O nome da conversa aparece sozinho e cada uma ganha um bichinho.`,
    i: () => html`<div class="tLista">${[['salmao', 'Planilha · somar vendas', 'pronto, abri o arquivo'], ['tamago', 'Site · trocar banner', 'digitando…'], ['maki', 'Fotos · renomear pasta', 'precisa de ti']].map(([id, t, s]) => html`<div><${Sushi} id=${id} w=${28} /><span><b>${t}</b><small>${s}</small></span></div>`)}</div>` },
  { t: 'Ele pergunta antes de mexer', p: () => html`Quando o Claude quer rodar algo, aparece <b>Pode</b>, <b>Sempre pode</b> ou <b>Não</b>. Tudo que ele fez fica em <b>Passos</b>, do lado direito.`,
    i: () => html`<div class="tMini"><div class="tB eu">organiza os arquivos da pasta Downloads</div><div class="tAsk">Posso mover 42 arquivos pra pastas por tipo?<div><span>Pode</span><span>Sempre pode</span><span>Não</span></div></div><div class="tPassos"><em>3 passos</em> leu a pasta · separou por tipo</div></div>` },
  { t: 'Prefere falar? Grava um áudio', p: () => html`Clica no microfone ou aperta ${atalho('Ctrl+Shift+A')}. Vira texto no próprio computador, nada sai dele, e tu confere antes de mandar.`,
    i: () => html`<div class="tMini"><div class="tCampo"><span>"cria uma lista de compras pra semana…"</span><i class="rec"><${Ic} n="square" t=${11} /></i><i class="env"><${Ic} n="arrow-up" t=${13} /></i></div></div>` },
  { t: 'Cada agente é uma bolha', p: () => html`Pede tudo no campo de baixo que o Bento separa por cliente. Cada agente vira uma <b>bolha</b>: quem precisa de ti desce pra perto do campo. Clica nela pra ver a conversa.`,
    i: () => html`<div class="tMos">${[['amber', 'Planilha', 1], ['lacca', 'Fotos'], ['ok', 'Site'], ['ok', 'Lista']].map(([c, t, sel]) => html`<div class=${sel ? 'sel' : ''}><i style=${{ background: `var(--${c})` }} />${t}</div>`)}</div>` },
  { t: 'Aprende enquanto usa', p: () => html`Quando tu conclui uma conversa (${atalho('Ctrl+W')}), o Bento anota o que deu pra aprender ali. Fica tudo na <b>Trilha</b> (${atalho('Ctrl+Shift+L')}).`,
    i: () => html`<div class="tTrilha">${[['Atalhos de planilha', 'pratiquei'], ['O que é um terminal', 'vi'], ['Organizar pastas', 'manjo']].map(([a, b]) => html`<div>${a}<small>${b}</small></div>`)}</div>` },
  { t: 'Pronto, é contigo', p: () => html`Tema, sons e modo escuro ficam em <b>Ajustes</b> (${atalho('Ctrl+,')}). Quer ver isso de novo? Tá lá também, em <b>Ver tutorial</b>.`, i: () => html`<${Sushi} id="onigiri" w=${96} anima="pula" />` },
]
function fechaTut() { muda({ tutorial: false, tutPasso: 0 }); ajusta({ tutorialVisto: true }); focar() }
function Tutorial() {
  const n = S.tutPasso, s = TUT[n], ult = n === TUT.length - 1, vai = d => muda({ tutPasso: n + d })
  return html`<div class="fundoModal tut"><div class="tutCard" key=${n} role="dialog" aria-label="Tutorial do Bento"><div class="tutIlu">${s.i()}</div>
    <div class="tutTxt"><b>${s.t}</b><p>${s.p()}</p></div>
    <div class="tutRod"><div class="tutPts">${TUT.map((_, k) => html`<i class=${k === n ? 'on' : ''} />`)}</div>
      ${!ult && html`<button class="pil tutPular" onClick=${fechaTut}>Pular</button>`}${n > 0 && html`<button class="pil" onClick=${() => vai(-1)}>Voltar</button>`}
      <button class="pil pri" autofocus onClick=${() => ult ? fechaTut() : vai(1)}>${ult ? 'Começar' : 'Próximo'}</button></div></div></div>`
}

// raiz

let ultSelo = -1, ultTinta
function App() {
  const c = atual(), dk = escuro(S.v), p = paleta(dk, c?.sushiId), esp = lista().filter(c => c.state === 'attention').length
  useEffect(() => {
    document.documentElement.style.colorScheme = dk ? 'dark' : 'light'
    if (ultTinta !== p['--ink']) mandar('barra', { tinta: ultTinta = p['--ink'] })
    if (esp !== ultSelo) {
      ultSelo = esp
      const k = document.createElement('canvas'), g = k.getContext('2d'); k.width = k.height = 32
      g.fillStyle = '#c2412d'; g.beginPath(); g.arc(16, 16, 16, 0, 7); g.fill(); g.fillStyle = '#fff'; g.font = 'bold 22px Segoe UI'; g.textAlign = 'center'; g.fillText(esp > 9 ? '9+' : esp, 16, 24)
      mandar('selo', { n: esp, png: k.toDataURL() })
    }
  })
  return html`<div class="app" style=${{ ...p, '--z': S.v.chatZoom }}><div class="arrasta" />
    <button class="dot cheio opcoes" title="Opções" aria-label="Opções" onClick=${e => deBotao(e, menuGeral())}><${Ic} n="ellipsis" /></button>
    <div class="palco">
      ${!S.login && html`<div class="entrar"><${Ic} n="log-in" /><span><b>Entra na tua conta do Claude pra começar</b><small>Abre um terminal e o navegador. É só na primeira vez.</small></span><button class="pil pri" onClick=${() => mandar('pty:abrir', { tipo: 'login' })}>Entrar</button></div>`}
      <div class="topoUso"><${Uso} /></div>
      ${S.nova && html`<button class="atualizar" disabled=${S.atualizando} onClick=${atualizar}>${S.atualizando ? html`<${Roda} /> Baixando…` : 'Atualizar o Bento (' + S.nova + ')'}</button>`}
      ${S.trilha ? html`<${Trilha} />` : html`<${Bolhas} />`}</div>
    ${S.arquivo && html`<${Arquivadas} />`}${S.ajustes && html`<${Ajustes} />`}${S.zapAberto && html`<${Zap} />`}${S.tutorial && html`<${Tutorial} />`}${S.toast && html`<div class="toast">${S.toast}</div>`}</div>${S.menu && html`<div style=${p}><${Menu} /></div>`}`
}

// atalhos (Ctrl no Windows, ⌘ no Mac). Sem Ctrl+Alt: no teclado ABNT isso é o AltGr

addEventListener('keydown', e => {
  if (S.tutorial) {
    if (e.key === 'Escape') fechaTut()
    else if (e.key === 'ArrowRight' && S.tutPasso < TUT.length - 1) muda({ tutPasso: S.tutPasso + 1 })
    else if (e.key === 'ArrowLeft' && S.tutPasso > 0) muda({ tutPasso: S.tutPasso - 1 })
    else if (!(e.key === 'Enter' || e.key === 'Tab' || e.key === ' ')) return e.preventDefault()
    return
  }
  if (e.key === 'Escape') {
    if (S.menu) return muda({ menu: null })
    if (S.ajustes) return muda({ ajustes: false })
    if (S.arquivo) return muda({ arquivo: null })
    if (S.zapAberto) return muda({ zapAberto: false })
    if (dit.estado === 'gravando') return cancelaDit()
    const c = atual()
    if (c && !e.defaultPrevented && e.target.tagName !== 'INPUT' && (c.state === 'working' || c.state === 'attention') && !ui(c.id).texto) return chamar('interromper', c.id)
    if (c) return fecha()
    if (S.historico || S.trilha) muda({ historico: false, trilha: false })
    return
  }
  if (!(e.ctrlKey || e.metaKey) || e.altKey) return
  const k = e.key.toLowerCase(), l = lista(), i = l.findIndex(c => c.id === S.sel), c = atual()
  const anda = d => { if (l.length) { seleciona(l[(i + d + l.length) % l.length].id); focar() } }
  const zoom = z => ajusta({ chatZoom: Math.round(Math.max(.7, Math.min(2, z)) * 10) / 10 })
  const f = e.shiftKey
    ? { l: () => muda({ trilha: !S.trilha, sel: null }), t: () => mandar('pty:abrir', { tipo: 'shell' }), d: alternaModo, a: () => c && ditar(c), tab: () => anda(-1), '+': () => zoom(S.v.chatZoom + .1) }[k]
    : { n: nova, t: nova, w: () => c && chamar('concluir', c.id), ',': () => muda({ ajustes: !S.ajustes }), tab: () => anda(1), '=': () => zoom(S.v.chatZoom + .1), '+': () => zoom(S.v.chatZoom + .1), '-': () => zoom(S.v.chatZoom - .1), 0: () => zoom(1),
      j: () => { const x = l.find(c => c.state === 'attention'); if (x) { seleciona(x.id); focar() } } }[k]
  const num = !e.shiftKey && /^[1-9]$/.test(k) && (k === '9' ? l.at(-1) : l[k - 1])
  if (num) { seleciona(num.id); focar() }
  if (f) f()
  if (f || num) e.preventDefault()
})
addEventListener('dragover', e => e.preventDefault())
addEventListener('drop', e => e.preventDefault())

const { convs, selecionada, prefs, central } = await chamar('tudo')
for (const c of convs) S.convs.set(c.id, c)
muda({ ordem: convs.map(c => c.id), sel: selecionada, central, v: prefs, tutorial: !prefs.tutorialVisto })
focar()
chamar('logado').then(ok => { muda({ login: ok !== false }); lerUso() })
setInterval(lerUso, 180000)
chamar('clientes').then(clientes => muda({ clientes }))
chamar('zapEstado').then(zap => muda({ zap }))
procurar()
setInterval(procurar, 18e5)
setInterval(pinta, 60000)
