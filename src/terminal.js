// Janela de terminal com abas (PowerShell, Claude). Cada aba é um ConPTY.
const fs = require('node:fs')
const path = require('node:path')
const { randomUUID } = require('node:crypto')
const { BrowserWindow, ipcMain } = require('electron')
const pty = require('node-pty')
const prefs = require('./prefs')
const amb = require('./ambiente')

const status = path.join(prefs.pasta, 'status')
fs.rmSync(status, { recursive: true, force: true })
fs.mkdirSync(status, { recursive: true })

// estado do Claude na aba: hooks só desta execução (--settings), sem mexer no settings.json do usuário
const ganchos = path.join(prefs.pasta, 'ganchos.json')
const g = s => [{ hooks: [{ type: 'command', command: `printf ${s} > "$BENTO_STATUS"` }] }]
fs.writeFileSync(ganchos, JSON.stringify({ hooks: { UserPromptSubmit: g('working'), PostToolUse: g('working'), PermissionRequest: g('attention'), Stop: g('done'), SessionEnd: g('fim') } }))

const abas = new Map()
let janela, criar, relogio

const aspas = s => amb.win ? `'${s.replaceAll("'", "''")}'` : `'${s.replaceAll("'", "'\\''")}'`
function comando(tipo, sessao) {
  if (tipo === 'shell') return null
  const exe = (amb.win ? '& ' : '') + aspas(amb.claude())
  if (tipo === 'login') return exe + ' auth login'
  if (tipo === 'atualizar') return exe + ' install'
  const v = prefs.valores
  return exe + (v.skipPermissions ? ' --dangerously-skip-permissions' : '') + (v.chrome ? ' --chrome' : '') + ' --settings ' + aspas(ganchos) + (sessao ? ' --resume ' + aspas(sessao) : '')
}

const manda = (c, d) => { if (janela && !janela.isDestroyed()) janela.webContents.send(c, d) }

async function aba({ tipo = 'shell', cwd, sessao } = {}) {
  await amb.pronto
  const id = randomUUID(), cmd = comando(tipo, sessao)
  // RemoteSigned só neste processo: sem isso o npm.ps1 é bloqueado num Windows novo
  const [exe, args] = amb.win
    ? ['powershell.exe', ['-NoLogo', '-ExecutionPolicy', 'RemoteSigned', ...(cmd ? ['-NoExit', '-Command', cmd] : [])]]
    : [process.env.SHELL || '/bin/zsh', cmd ? ['-lic', cmd + '; exec $SHELL -l'] : ['-l']]
  const arq = path.join(status, id)
  const p = pty.spawn(exe, args, { name: 'xterm-256color', cols: 100, rows: 30, cwd: cwd && fs.existsSync(cwd) ? cwd : amb.home,
    env: amb.env({ TERM: 'xterm-256color', COLORTERM: 'truecolor', BENTO_STATUS: arq.replaceAll('\\', '/') }) })
  const a = { id, p, arq, estado: '', tipo, titulo: { shell: 'Terminal', login: 'Entrar', atualizar: 'Atualizar' }[tipo] || 'Claude' }
  abas.set(id, a)
  manda('aba', { id, titulo: a.titulo })
  p.onData(d => manda('dados', { id, d }))
  p.onExit(() => {
    if (!abas.delete(id)) return
    fs.rmSync(arq, { force: true }); manda('fechou', id)
    if (tipo === 'login') module.exports.aoLogar()
  })
}

function abrir(o) {
  if (janela && !janela.isDestroyed()) { if (janela.isMinimized()) janela.restore(); janela.focus(); return aba(o) }
  janela = criar('terminal.html', { width: 900, height: 560, minWidth: 420, minHeight: 240, title: 'Bento Terminal' })
  janela.webContents.once('did-finish-load', () => aba(o))
  relogio = setInterval(() => {
    for (const a of abas.values()) {
      let s = ''
      try { s = fs.readFileSync(a.arq, 'utf8').trim() } catch {}
      if (s !== a.estado) { a.estado = s; manda('estado', { id: a.id, s }) }
    }
  }, 500)
  janela.on('closed', () => {
    clearInterval(relogio); janela = null
    for (const a of abas.values()) a.p.kill()
    abas.clear()
  })
}

ipcMain.on('pty:escrever', (_e, { id, d }) => abas.get(id)?.p.write(d))
ipcMain.on('pty:tamanho', (_e, { id, c, l }) => { if (c > 1 && l > 1) abas.get(id)?.p.resize(c, l) })
ipcMain.on('pty:fechar', (_e, id) => abas.get(id)?.p.kill())
ipcMain.on('pty:abrir', (_e, o) => abrir(o))

module.exports = {
  iniciar(f) { criar = f }, abrir, aoLogar() {},
  get ocupadas() { return [...abas.values()].filter(a => a.estado === 'working' || a.estado === 'attention').length },
  get janela() { return janela },
}
