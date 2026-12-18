#!/usr/bin/env node
// Claude de mentira pro teste da Central: cria rascunho, pede pra enviar, lê resposta. Nada sai do computador.
import { DatabaseSync } from 'node:sqlite'
import readline from 'node:readline'
import fs from 'node:fs'
import path from 'node:path'
const a = process.argv.slice(2), dados = process.env.FALSO_DADOS
fs.appendFileSync(path.join(dados, 'falso-args.log'), JSON.stringify(a) + '\n')
if (a.includes('--version')) { console.log('0.0.0'); process.exit(0) }
if (a[0] === 'auth') { console.log('{"loggedIn":true}'); process.exit(0) }
if (!a.includes('--input-format')) {
  let p = ''
  process.stdin.on('data', d => { p += d }).on('end', () => {
    if (p.startsWith('Você é a Central')) console.log(JSON.stringify({ acoes: [{ tipo: 'nova', cliente: 'Loja Exemplo', area: 'Home', demanda: 'Banner da home', pedido: 'pede o ok do banner' }] }))
    else if (p.startsWith('Resuma')) console.log('Você pediu o ok do banner; a mensagem está pronta e falta enviar.')
    process.exit(0)
  })
} else {
  const emite = o => console.log(JSON.stringify(o))
  const db = () => new DatabaseSync(path.join(dados, 'whatsapp', 'wa.db'))
  let n = 0, pend = null
  const tool = (name, input, result) => { const id = 't' + ++n; emite({ type: 'assistant', message: { id: 'm' + n, content: [{ type: 'tool_use', id, name, input }] } }); if (result != null) emite({ type: 'user', message: { content: [{ type: 'tool_result', tool_use_id: id, content: result }] } }); return id }
  const fim = t => { emite({ type: 'assistant', message: { id: 'f' + ++n, content: [{ type: 'text', text: t }] } }); emite({ type: 'result', subtype: 'success', is_error: false }) }
  readline.createInterface({ input: process.stdin }).on('line', l => {
    const o = JSON.parse(l)
    if (o.type === 'control_response') {
      const ok = o.response.response.behavior === 'allow'
      if (ok) { db().prepare("UPDATE drafts SET status='enviado', sent_at=? WHERE id=1").run(Math.floor(Date.now() / 1000) - 60); emite({ type: 'user', message: { content: [{ type: 'tool_result', tool_use_id: pend, content: 'Enviado para Fulano Teste.' }] } }) }
      fim((ok ? 'Mandei.' : 'Não mandei.') + '\n[[central: esperando | Banner da home | esperando o Fulano]]')
      return
    }
    const t = o.message.content
    emite({ type: 'system', subtype: 'init', session_id: 's1', model: 'claude-sonnet-falso' })
    if (t.startsWith('Pode mandar')) {
      pend = tool('mcp__whatsapp__enviar_rascunho', { id: 1 })
      emite({ type: 'control_request', request_id: 'r1', request: { subtype: 'can_use_tool', tool_name: 'mcp__whatsapp__enviar_rascunho', input: { id: 1 } } })
    } else if (t.startsWith('[Vigia')) fim('Posso publicar o banner? O Fulano aprovou.\n[[central: precisa | Banner da home | aprovado, falta teu ok]]')
    else {
      db().prepare("INSERT OR REPLACE INTO drafts (id, chat_jid, text, status, created_at) VALUES (1, '5500000000000@s.whatsapp.net', 'Segue a prévia do banner, pode aprovar?', 'pendente', 1)").run()
      tool('mcp__whatsapp__criar_rascunho', { conversa: 'Fulano' }, 'Rascunho #1 para Fulano Teste:\nSegue a prévia do banner, pode aprovar?')
      fim('Deixei a mensagem pronta. Depois do ok publico.\n[[central: precisa | Banner da home | falta teu ok]]')
    }
  })
}
