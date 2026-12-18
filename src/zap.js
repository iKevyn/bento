// WhatsApp de quem usa o Bento: sobe a ponte (ponte/bridge.js) como filha, mostra o QR e lê o banco.
// Tudo fica em <dados do Bento>/whatsapp, no computador da pessoa. Nada disso vai no instalador.
const fs = require('node:fs')
const path = require('node:path')
const { spawn } = require('node:child_process')
const prefs = require('./prefs')
const amb = require('./ambiente')

const pasta = path.join(prefs.pasta, 'whatsapp')
const PORTA = String(process.env.BENTO_WA_PORTA || 47831)
const PONTE = path.join(__dirname, '..', 'ponte')
const ENVIOS = ['mcp__whatsapp__enviar_rascunho', 'mcp__whatsapp__enviar_arquivo']

function ambiente() {
  const whisper = path.join(amb.deps, 'whisper')
  return { ELECTRON_RUN_AS_NODE: '1', NODE_NO_WARNINGS: '1', WA_DATA: pasta, WA_BRIDGE_PORT: PORTA, WA_ALLOW_SEND: '1',
    WA_WHISPER: amb.win ? path.join(whisper, 'whisper-cli.exe') : 'whisper-cli',
    WA_MODELO: path.join(whisper, 'ggml-small-q5_1.bin') }
}

let ponte = null, volta, caiu = ''
function ligar() {
  if (ponte || !prefs.valores.zap) return
  clearTimeout(volta)
  fs.mkdirSync(pasta, { recursive: true, mode: 0o700 })
  const log = fs.openSync(path.join(pasta, 'ponte.log'), 'a')
  const p = spawn(process.execPath, [path.join(PONTE, 'bridge.js')], { env: { ...process.env, ...ambiente() }, stdio: ['pipe', log, log], windowsHide: true })
  fs.closeSync(log)
  ponte = p
  p.on('error', e => { caiu = e.message })
  p.on('exit', c => {
    if (ponte !== p) return
    ponte = null
    // 0 = o celular encerrou a sessão: apaga a credencial velha e espera um novo "Conectar"
    if (c === 0) { caiu = 'A sessão foi encerrada no celular. Conecta de novo.'; fs.rmSync(path.join(pasta, 'auth'), { recursive: true, force: true }); prefs.mudar({ zap: false }) }
    else if (prefs.valores.zap) volta = setTimeout(ligar, 5000)
  })
}
function parar() { clearTimeout(volta); const p = ponte; ponte = null; if (p) { p.stdin.end(); amb.matar(p) } }

function conectar() { caiu = ''; prefs.mudar({ zap: true }); ligar(); return estado() }
function desconectar() {
  prefs.mudar({ zap: false }); parar()
  // tira a credencial deste PC; as mensagens salvas ficam
  fs.rmSync(path.join(pasta, 'auth'), { recursive: true, force: true })
  fs.rmSync(path.join(pasta, 'qr.png'), { force: true })
  return estado()
}

let db = null
function banco() {
  if (db) return db
  const f = path.join(pasta, 'wa.db')
  if (!fs.existsSync(f)) return null
  try {
    const { DatabaseSync } = require('node:sqlite')
    const d = new DatabaseSync(f, { readOnly: true })
    d.prepare('SELECT 1 FROM messages LIMIT 1').get()
    d.exec('PRAGMA busy_timeout = 60')
    db = d
  } catch {}
  return db
}
const linha = (sql, ...a) => { try { return banco()?.prepare(sql).get(...a) } catch { return undefined } }

const rascunho = id => linha('SELECT chat_jid AS jid, text AS texto, status, sent_at AS enviado FROM drafts WHERE id = ?', id)

const TIPOS = { imageMessage: '[foto]', audioMessage: '[áudio]', videoMessage: '[vídeo]', ptvMessage: '[vídeo]', documentMessage: '[documento]', contactMessage: '[contato]' }
/** última mensagem de outra pessoa nessa conversa depois de `ts` */
function recebida(jid, depois, nome) {
  const r = linha(`SELECT text, transcript, type, push_name, ts FROM messages WHERE chat_jid = ? AND from_me = 0 AND ts > ?
    AND type IN ('conversation','extendedTextMessage','imageMessage','audioMessage','videoMessage','documentMessage','ptvMessage','contactMessage')
    ORDER BY ts DESC LIMIT 1`, jid, depois)
  if (!r) return null
  const quem = jid.endsWith('@g.us') ? r.push_name || nome : nome
  return { jid, nome: quem, texto: [TIPOS[r.type], r.transcript || r.text].filter(Boolean).join(' '), ts: Number(r.ts) }
}

function estado() {
  const kv = k => linha('SELECT v FROM kv WHERE k = ?', k)?.v
  const ligado = !!prefs.valores.zap
  const conectado = ligado && kv('status') === 'conectado' && Date.now() / 1000 - Number(kv('heartbeat') || 0) < 150
  let qr = null
  if (ligado && !conectado) try { qr = 'data:image/png;base64,' + fs.readFileSync(path.join(pasta, 'qr.png')).toString('base64') } catch {}
  return { ligado, conectado, qr, aviso: caiu, numero: conectado ? String(kv('me') || '').split('@')[0].split(':')[0] : null }
}

/** argumentos do claude: o MCP do WhatsApp só nas conversas do Bento, e todo envio passa por ele */
function args() {
  if (!prefs.valores.zap) return []
  const cfg = path.join(prefs.pasta, 'mcp-whatsapp.json')
  prefs.gravar('mcp-whatsapp.json', JSON.stringify({ mcpServers: { whatsapp: { command: process.execPath, args: [path.join(PONTE, 'mcp.js')], env: ambiente() } } }, null, 2))
  return ['--mcp-config', cfg, '--settings', JSON.stringify({ permissions: { ask: ENVIOS } })]
}

module.exports = { pasta, ENVIOS, ligar, parar, conectar, desconectar, estado, rascunho, recebida, args, ambiente }
