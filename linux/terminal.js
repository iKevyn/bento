// abre o claude no terminal do Ubuntu (entrar na conta, continuar uma conversa, atualizar)
const { spawn } = require('node:child_process')
const { ipcMain } = require('electron')
const amb = require('../src/ambiente')

function abrir({ tipo, cwd, sessao } = {}) {
  const claude = amb.claude()
  const cmd = tipo === 'login' ? [claude, 'auth', 'login'] : tipo === 'atualizar' ? [claude, 'update'] : tipo === 'claude' ? [claude, ...(sessao ? ['--resume', sessao] : [])] : []
  // argumentos vão separados pro bash: nada de montar linha de comando com texto
  const args = ['--', 'bash', '-c', '"$@"; exec bash', 'bento', ...(cmd.length ? cmd : ['true'])]
  const p = spawn('gnome-terminal', args, { cwd: cwd || amb.home, env: amb.env(), detached: true, stdio: 'ignore' })
  p.on('error', () => spawn('x-terminal-emulator', ['-e', 'bash', '-c', '"$@"; exec bash', 'bento', ...(cmd.length ? cmd : ['true'])], { cwd: cwd || amb.home, env: amb.env(), detached: true, stdio: 'ignore' }).on('error', () => {}).unref())
  p.unref()
}
let aoLogar = () => {}
ipcMain.on('pty:abrir', (_e, o) => {
  abrir(o)
  if (o?.tipo === 'login') { const t = setInterval(async () => { if (await amb.logado()) { clearInterval(t); aoLogar() } }, 4000); setTimeout(() => clearInterval(t), 600000) }
})
module.exports = { iniciar() {}, abrir, aoLogar: f => { aoLogar = f }, ocupadas: 0 }
