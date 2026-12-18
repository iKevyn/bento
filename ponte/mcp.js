// Servidor MCP (stdio) usado pelas conversas do Bento.
// Lê o banco local e cria rascunhos. Envio real só existe com WA_ALLOW_SEND=1.
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js'
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js'
import { z } from 'zod'
import { execFile } from 'node:child_process'
import { readFileSync, existsSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir, homedir } from 'node:os'
import path from 'node:path'
import { openDb, DATA, canonJid } from './db.js'

const db = openDb()
const ALLOW_SEND = process.env.WA_ALLOW_SEND === '1'
const PORT = Number(process.env.WA_BRIDGE_PORT || 47831)

const NAME = `COALESCE(NULLIF(c.name,''), NULLIF(ct.name,''), NULLIF(ct.notify,''), c.jid)`
const fmtTime = (ts) => ts ? new Date(ts * 1000).toLocaleString('pt-BR', { dateStyle: 'short', timeStyle: 'short' }) : '?'
const text = (s) => ({ content: [{ type: 'text', text: s }] })
const fail = (s) => ({ content: [{ type: 'text', text: s }], isError: true })

function senderName (jid, pushName) {
  if (jid === 'me') return 'Eu'
  const r = db.prepare('SELECT COALESCE(NULLIF(name,\'\'), NULLIF(notify,\'\')) AS n FROM contacts WHERE jid = ?').get(jid)
  return r?.n || pushName || (jid || '?').split('@')[0]
}

// Aceita JID, número ou parte do nome.
function resolveChat (q) {
  q = String(q).trim()
  if (q.includes('@')) return { jid: canonJid(db, q) }
  const digits = q.replace(/\D/g, '')
  if (digits.length >= 10 && digits.length === q.replace(/[\s()+-]/g, '').length) {
    const r = db.prepare('SELECT jid FROM chats WHERE jid LIKE ? ORDER BY last_ts DESC LIMIT 1').get(`%${digits.slice(-8)}%@s.whatsapp.net`)
    return { jid: r?.jid || `${digits}@s.whatsapp.net` }
  }
  const rows = db.prepare(`SELECT c.jid, ${NAME} AS name FROM chats c LEFT JOIN contacts ct ON ct.jid = c.jid
    WHERE ${NAME} LIKE ? ORDER BY c.last_ts DESC LIMIT 6`).all(`%${q}%`)
  if (rows.length === 0) return { error: `Nenhuma conversa com "${q}".` }
  if (rows.length > 1 && rows[0].name.toLowerCase() !== q.toLowerCase()) {
    return { error: `Mais de uma conversa para "${q}": ` + rows.map(r => `${r.name} (${r.jid})`).join('; ') + '. Use o JID.' }
  }
  return { jid: rows[0].jid }
}

const MEDIA_TYPES = new Set(['imageMessage', 'audioMessage', 'videoMessage', 'documentMessage', 'stickerMessage'])
function fmtMsg (m) {
  let line = `[${fmtTime(m.ts)}] ${senderName(m.sender_jid, m.push_name)}: ${m.text}`
  if (MEDIA_TYPES.has(m.type) && m.type !== 'stickerMessage') {
    line += m.raw || m.media_path ? ` (mídia ${m.id} — use ver_midia)` : ' (mídia antiga, indisponível)'
  }
  if (m.transcript) line += `\n    ↳ transcrição: ${m.transcript}`
  return line
}

async function bridge (route, body) {
  const tokenFile = path.join(DATA, 'token')
  if (!existsSync(tokenFile)) throw new Error('WhatsApp não conectado (sem token).')
  const res = await fetch(`http://127.0.0.1:${PORT}${route}`, {
    method: 'POST',
    headers: { authorization: `Bearer ${readFileSync(tokenFile, 'utf8').trim()}`, 'content-type': 'application/json' },
    body: JSON.stringify(body)
  }).catch(() => { throw new Error('A ponte não está rodando (Bento › ⋯ › WhatsApp).') })
  const j = await res.json()
  if (!res.ok) throw new Error(j.error || res.status)
  return j
}

const run = (cmd, args) => new Promise((res, rej) => execFile(cmd, args, { maxBuffer: 20e6, timeout: 600e3 }, (e, out, err) => e ? rej(new Error(err || e.message)) : res(out)))
const MODEL = process.env.WA_MODELO || ''
const WHISPER = process.env.WA_WHISPER || 'whisper-cli'

async function transcribe (file) {
  if (!existsSync(MODEL)) throw new Error('Transcritor não está instalado neste computador.')
  // o áudio do WhatsApp é Opus e o whisper só lê WAV: converte aqui, sem depender de ffmpeg
  const { OggOpusDecoder } = await import('ogg-opus-decoder')
  const dec = new OggOpusDecoder({ forceStereo: false })
  await dec.ready
  const { channelData, sampleRate } = await dec.decodeFile(new Uint8Array(readFileSync(file)))
  dec.free()
  const pasta = path.dirname(WHISPER), nome = `wa-${process.pid}-${Date.now()}.wav`
  const wav = path.join(path.isAbsolute(WHISPER) ? pasta : tmpdir(), nome)
  try {
    writeFileSync(wav, wav16k(channelData[0], sampleRate))
    const out = await run(WHISPER, ['-m', MODEL, '-l', 'pt', '-nt', '-np', '-f', wav])
    return out.replace(/\s+/g, ' ').trim() || '(áudio sem fala)'
  } finally { rmSync(wav, { force: true }) }
}
function wav16k (pcm, taxa) {
  const n = Math.floor(pcm.length * 16000 / taxa), b = Buffer.alloc(44 + n * 2)
  b.write('RIFF', 0); b.writeUInt32LE(36 + n * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16)
  b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22); b.writeUInt32LE(16000, 24); b.writeUInt32LE(32000, 28)
  b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(n * 2, 40)
  for (let i = 0; i < n; i++) b.writeInt16LE(Math.max(-1, Math.min(1, pcm[Math.floor(i * taxa / 16000)])) * 32767, 44 + i * 2)
  return b
}

// Saúde da ponte: o status em kv pode ficar "conectado" se o processo morrer sem aviso;
// o heartbeat (a cada 30s) é a fonte da verdade.
const getKv = (k) => db.prepare('SELECT v FROM kv WHERE k = ?').get(k)?.v
function health () {
  const hb = Number(getKv('heartbeat') || 0), age = Math.floor(Date.now() / 1000) - hb
  const status = getKv('status') || 'nunca conectou'
  const ok = status === 'conectado' && hb && age < 150
  let gaps = []; try { gaps = JSON.parse(getKv('gaps') || '[]') } catch {}
  return { ok, hb, age, status, gaps }
}
// Aviso pro topo das leituras quando o banco pode estar incompleto.
function staleWarning () {
  const h = health()
  if (h.ok) return ''
  const since = h.hb ? ` desde ${fmtTime(h.hb)}` : ''
  return `⚠ Ponte fora do ar${since} (${h.status}). Mensagens depois disso NÃO estão no banco.\n\n`
}
function gapWarning (jid) {
  const now = Math.floor(Date.now() / 1000)
  const g = health().gaps.filter(g => now - g.to < 3 * 86400 && !getKv(`gf:${jid}:${g.from}`)).pop()
  return g ? `\n\n⚠ A ponte ficou fora de ${fmtTime(g.from)} até ${fmtTime(g.to)}; pode faltar mensagem desse período nesta conversa.` : ''
}

const chatLabel = (jid) => db.prepare(`SELECT ${NAME} AS name FROM chats c LEFT JOIN contacts ct ON ct.jid = c.jid WHERE c.jid = ?`).get(jid)?.name || jid

const server = new McpServer({ name: 'whatsapp', version: '0.1.0' })

server.registerTool('status', {
  description: 'Mostra se a ponte do WhatsApp está conectada e quantas conversas/mensagens existem no banco local.'
}, async () => {
  const kv = Object.fromEntries(db.prepare('SELECT k, v FROM kv').all().map(r => [r.k, r.v]))
  const n = db.prepare('SELECT (SELECT COUNT(*) FROM chats) AS chats, (SELECT COUNT(*) FROM messages) AS msgs, (SELECT MAX(ts) FROM messages) AS last').get()
  const pend = db.prepare("SELECT COUNT(*) AS n FROM drafts WHERE status = 'pendente'").get().n
  const h = health()
  const ponte = h.ok ? `conectado (último sinal há ${h.age}s)` : `FORA DO AR — ${h.status}${h.hb ? `, último sinal ${fmtTime(h.hb)}` : ''}`
  const lastGap = h.gaps.at(-1)
  const gapLine = lastGap ? `\nÚltimo buraco: ${fmtTime(lastGap.from)} → ${fmtTime(lastGap.to)}` : ''
  return text(`Ponte: ${ponte}${gapLine}\nConta: ${kv.me || '?'}\nConversas: ${n.chats} · Mensagens: ${n.msgs} · Última: ${fmtTime(n.last)}\nRascunhos pendentes: ${pend}\nEnvio direto: ${ALLOW_SEND ? 'LIGADO' : 'desligado (só rascunho + copiar)'}`)
})

server.registerTool('listar_conversas', {
  description: 'Lista conversas recentes. Com apenas_sem_resposta=true, mostra só as que a última mensagem NÃO foi minha (aguardando resposta).',
  inputSchema: {
    limite: z.number().int().min(1).max(100).default(20),
    apenas_sem_resposta: z.boolean().default(false),
    incluir_grupos: z.boolean().default(false),
    horas: z.number().int().min(1).optional().describe('Só conversas com mensagem nas últimas N horas'),
    busca: z.string().optional().describe('Filtra pelo nome')
  }
}, async ({ limite, apenas_sem_resposta, incluir_grupos, horas, busca }) => {
  const since = horas ? Math.floor(Date.now() / 1000) - horas * 3600 : 0
  const rows = db.prepare(`
    SELECT c.jid, ${NAME} AS name, c.is_group,
      m.ts, m.from_me, m.text, m.sender_jid, m.push_name,
      (SELECT COUNT(*) FROM messages x WHERE x.chat_jid = c.jid AND x.from_me = 0
        AND x.ts > COALESCE((SELECT MAX(ts) FROM messages y WHERE y.chat_jid = c.jid AND y.from_me = 1), 0)) AS sem_resp
    FROM chats c
    LEFT JOIN contacts ct ON ct.jid = c.jid
    JOIN messages m ON m.chat_jid = c.jid AND m.ts = (SELECT MAX(ts) FROM messages z WHERE z.chat_jid = c.jid)
    WHERE (? = 1 OR c.is_group = 0) AND m.ts >= ? AND (? IS NULL OR ${NAME} LIKE ?)
      AND (? = 0 OR m.from_me = 0)
    GROUP BY c.jid ORDER BY m.ts DESC LIMIT ?`).all(
    incluir_grupos ? 1 : 0, since, busca ?? null, `%${busca ?? ''}%`, apenas_sem_resposta ? 1 : 0, limite)
  if (!rows.length) return text(staleWarning() + 'Nada encontrado.')
  return text(staleWarning() + rows.map(r => {
    const who = r.from_me ? 'Eu' : (r.is_group ? senderName(r.sender_jid, r.push_name) : r.name)
    const prev = (r.text || '').replace(/\s+/g, ' ').slice(0, 120)
    return `• ${r.name}${r.is_group ? ' [grupo]' : ''} — ${fmtTime(r.ts)}${r.sem_resp ? ` · ${r.sem_resp} sem resposta` : ''}\n  ${who}: ${prev}\n  jid: ${r.jid}`
  }).join('\n'))
})

server.registerTool('ler_mensagens', {
  description: 'Lê as últimas mensagens de uma conversa (por nome, número ou JID), em ordem cronológica.',
  inputSchema: { conversa: z.string(), limite: z.number().int().min(1).max(300).default(40) }
}, async ({ conversa, limite }) => {
  const r = resolveChat(conversa); if (r.error) return fail(r.error)
  // Se a conversa tem buraco pendente, pede ao WhatsApp o que faltou antes de ler (até ~10s).
  let rec = ''
  if (health().ok && gapWarning(r.jid)) {
    try {
      const h = await bridge('/history', { chat: r.jid })
      if (h.ok && h.novas > 0) rec = `\n\n✓ Recuperei ${h.novas} mensagens do período em que a ponte estava fora.`
    } catch {}
  }
  const rows = db.prepare('SELECT * FROM (SELECT * FROM messages WHERE chat_jid = ? ORDER BY ts DESC LIMIT ?) ORDER BY ts').all(r.jid, limite)
  if (!rows.length) return text(staleWarning() + `Sem mensagens salvas para ${chatLabel(r.jid)} (${r.jid}).`)
  return text(staleWarning() + `Conversa: ${chatLabel(r.jid)} (${r.jid})\n\n` + rows.map(fmtMsg).join('\n') + rec + gapWarning(r.jid))
})

server.registerTool('ver_midia', {
  description: 'Abre a mídia de uma mensagem (id mostrado em ler_mensagens): imagem/figurinha → mostra a imagem; áudio → transcreve (Whisper local); vídeo → um frame + transcrição; documento → caminho do arquivo.',
  inputSchema: { conversa: z.string(), id: z.string() }
}, async ({ conversa, id }) => {
  const r = resolveChat(conversa); if (r.error) return fail(r.error)
  const m = db.prepare('SELECT * FROM messages WHERE chat_jid = ? AND id = ?').get(r.jid, id)
  if (!m) return fail(`Mensagem ${id} não encontrada em ${chatLabel(r.jid)}.`)
  let media
  try { media = await bridge('/media', { chat: r.jid, id }) } catch (e) { return fail(`Não consegui baixar: ${e.message}`) }
  const head = `${senderName(m.sender_jid, m.push_name)} · ${fmtTime(m.ts)} · ${m.text}`
  try {
    if (m.type === 'imageMessage' || m.type === 'stickerMessage') {
      const mime = media.mimetype || (media.path.endsWith('.png') ? 'image/png' : media.path.endsWith('.webp') ? 'image/webp' : 'image/jpeg')
      return { content: [{ type: 'text', text: `${head}\narquivo: ${media.path}` }, { type: 'image', data: readFileSync(media.path).toString('base64'), mimeType: mime }] }
    }
    if (m.type === 'audioMessage' || m.type === 'videoMessage') {
      let t = m.transcript
      if (!t) { t = await transcribe(media.path); db.prepare('UPDATE messages SET transcript = ? WHERE chat_jid = ? AND id = ?').run(t, r.jid, id) }
      const content = [{ type: 'text', text: `${head}\narquivo: ${media.path}\ntranscrição: ${t}` }]
      if (m.type === 'videoMessage') {
        const jpg = media.path.replace(/\.[^.]+$/, '.frame.jpg')
        await run(FFMPEG, ['-y', '-loglevel', 'error', '-ss', '1', '-i', media.path, '-frames:v', '1', '-vf', 'scale=720:-2', jpg]).catch(() => {})
        if (existsSync(jpg)) content.push({ type: 'image', data: readFileSync(jpg).toString('base64'), mimeType: 'image/jpeg' })
      }
      return { content }
    }
    return text(`${head}\narquivo salvo em: ${media.path}`)
  } catch (e) { return fail(`Baixei (${media.path}) mas falhou ao processar: ${e.message}`) }
})

server.registerTool('buscar_mensagens', {
  description: 'Busca texto em todas as conversas.',
  inputSchema: { termo: z.string().min(2), limite: z.number().int().min(1).max(100).default(30) }
}, async ({ termo, limite }) => {
  const rows = db.prepare('SELECT * FROM messages WHERE text LIKE ? ORDER BY ts DESC LIMIT ?').all(`%${termo}%`, limite)
  if (!rows.length) return text('Nada encontrado.')
  return text(rows.map(m => `[${fmtTime(m.ts)}] ${chatLabel(m.chat_jid)} · ${senderName(m.sender_jid, m.push_name)}: ${m.text}\n  jid: ${m.chat_jid}`).join('\n'))
})

server.registerTool('exemplos_meu_estilo', {
  description: 'Retorna mensagens que EU enviei (opcionalmente numa conversa) para imitar meu tom ao rascunhar respostas.',
  inputSchema: { conversa: z.string().optional(), limite: z.number().int().min(5).max(200).default(60) }
}, async ({ conversa, limite }) => {
  let jid = null
  if (conversa) { const r = resolveChat(conversa); if (r.error) return fail(r.error); jid = r.jid }
  const rows = db.prepare(`SELECT text FROM messages WHERE from_me = 1 AND type IN ('conversation','extendedTextMessage')
    AND (? IS NULL OR chat_jid = ?) AND length(text) > 3 ORDER BY ts DESC LIMIT ?`).all(jid, jid, limite)
  return text(rows.map(r => `- ${r.text}`).join('\n') || 'Sem mensagens minhas salvas ainda.')
})

server.registerTool('criar_rascunho', {
  description: 'Salva uma resposta sugerida para uma conversa. NÃO envia nada. O usuário libera o envio pelo Bento.',
  inputSchema: { conversa: z.string(), texto: z.string().min(1) }
}, async ({ conversa, texto }) => {
  const r = resolveChat(conversa); if (r.error) return fail(r.error)
  const { lastInsertRowid } = db.prepare("INSERT INTO drafts (chat_jid, text, created_at) VALUES (?, ?, strftime('%s','now'))").run(r.jid, texto)
  return text(`Rascunho #${lastInsertRowid} para ${chatLabel(r.jid)}:\n${texto}`)
})

server.registerTool('listar_rascunhos', {
  description: 'Lista rascunhos (padrão: pendentes).',
  inputSchema: { status: z.enum(['pendente', 'enviado', 'descartado', 'todos']).default('pendente') }
}, async ({ status }) => {
  const rows = db.prepare("SELECT * FROM drafts WHERE (? = 'todos' OR status = ?) ORDER BY id DESC LIMIT 50").all(status, status)
  if (!rows.length) return text('Nenhum rascunho.')
  return text(rows.map(d => `#${d.id} [${d.status}] → ${chatLabel(d.chat_jid)}\n${d.text}`).join('\n\n'))
})

server.registerTool('editar_rascunho', {
  description: 'Troca o texto de um rascunho pendente.',
  inputSchema: { id: z.number().int(), texto: z.string().min(1) }
}, async ({ id, texto }) => {
  const r = db.prepare("UPDATE drafts SET text = ? WHERE id = ? AND status = 'pendente'").run(texto, id)
  return r.changes ? text(`Rascunho #${id} atualizado.`) : fail(`Rascunho #${id} não existe ou não está pendente.`)
})

server.registerTool('descartar_rascunho', {
  description: 'Descarta um rascunho.',
  inputSchema: { id: z.number().int() }
}, async ({ id }) => {
  const r = db.prepare("UPDATE drafts SET status = 'descartado' WHERE id = ? AND status = 'pendente'").run(id)
  return r.changes ? text(`Rascunho #${id} descartado.`) : fail(`Rascunho #${id} não está pendente.`)
})

if (ALLOW_SEND) {
  server.registerTool('enviar_rascunho', {
    description: 'ENVIA de verdade um rascunho pendente pelo WhatsApp. Só chame depois que o usuário aprovar explicitamente esse rascunho.',
    inputSchema: { id: z.number().int() }
  }, async ({ id }) => {
    const d = db.prepare("SELECT * FROM drafts WHERE id = ? AND status = 'pendente'").get(id)
    if (!d) return fail(`Rascunho #${id} não está pendente.`)
    try {
      await bridge('/send', { jid: canonJid(db, d.chat_jid), text: d.text })
      db.prepare("UPDATE drafts SET status = 'enviado', sent_at = strftime('%s','now') WHERE id = ?").run(id)
      return text(`Enviado para ${chatLabel(d.chat_jid)}.`)
    } catch (e) {
      db.prepare('UPDATE drafts SET error = ? WHERE id = ?').run(String(e.message || e), id)
      return fail(`Falhou: ${e.message || e}. A ponte está rodando? (Bento › ⋯ › WhatsApp)`)
    }
  })
}

if (ALLOW_SEND) {
  server.registerTool('enviar_arquivo', {
    description: 'ENVIA de verdade um arquivo local (imagem → foto; pdf/outros → documento) pelo WhatsApp. Só quando o usuário pedir explicitamente.',
    inputSchema: { conversa: z.string(), caminho: z.string(), legenda: z.string().optional() }
  }, async ({ conversa, caminho, legenda }) => {
    const r = resolveChat(conversa); if (r.error) return fail(r.error)
    const file = path.resolve(caminho.replace(/^~(?=\/)/, homedir()))
    if (!existsSync(file)) return fail(`Arquivo não existe: ${file}`)
    try {
      await bridge('/send', { jid: r.jid, file, text: legenda || '' })
      return text(`Enviado ${path.basename(file)} para ${chatLabel(r.jid)}.`)
    } catch (e) { return fail(`Falhou: ${e.message}`) }
  })
}

await server.connect(new StdioServerTransport())
