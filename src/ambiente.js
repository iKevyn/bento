// Onde está cada dependência. Tudo vem dentro do instalador (resources/deps);
// o que já existir no PC tem preferência, e o que vem junto cobre o que falta.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawn, execFile } = require('node:child_process')
const { app } = require('electron')

const win = process.platform === 'win32'
const deps = app.isPackaged ? path.join(process.resourcesPath, 'deps') : path.join(__dirname, '..', 'deps')
const home = os.homedir()

/** instalado pelo próprio Claude Code (esse se atualiza sozinho) ou o que veio no pacote */
function claude() {
  const proprio = path.join(home, '.local', 'bin', win ? 'claude.exe' : 'claude')
  return fs.existsSync(proprio) || !win ? proprio : path.join(deps, 'claude', 'claude.exe')
}
const claudeDoPacote = () => win && claude().startsWith(deps)

function env(extra = {}) {
  const e = { ...process.env }
  // no Windows a chave costuma ser "Path": deixa uma só
  const chave = Object.keys(e).find(k => k.toUpperCase() === 'PATH') || 'PATH'
  const atual = e[chave] || ''
  delete e[chave]
  const lista = [path.dirname(claude()), atual]
  if (win) {
    lista.push(path.join(process.env.APPDATA || '', 'npm'), path.join(deps, 'git', 'cmd'), path.join(deps, 'node'))
    if (!e.CLAUDE_CODE_GIT_BASH_PATH) e.CLAUDE_CODE_GIT_BASH_PATH = path.join(deps, 'git', 'bin', 'bash.exe')
    // a pasta do app é trocada a cada instalação: quem atualiza o claude do pacote é o botão dos Ajustes
    if (claudeDoPacote()) e.DISABLE_AUTOUPDATER = '1'
  } else lista.push('/opt/homebrew/bin', '/usr/local/bin')
  e.PATH = lista.join(path.delimiter)
  for (const k of ['ELECTRON_RUN_AS_NODE', 'BENTO_STATUS', 'CLAUDECODE', 'CLAUDE_CODE_ENTRYPOINT']) delete e[k]
  return { ...e, TERM_PROGRAM: 'Bento', ...extra }
}

/** o Git portátil termina de se montar na primeira vez (o arquivo se apaga sozinho no fim) */
const pronto = new Promise(ok => {
  const git = path.join(deps, 'git')
  if (!win || !fs.existsSync(path.join(git, 'post-install.bat'))) return ok()
  const p = execFile(path.join(git, 'git-bash.exe'), ['--no-needs-console', '--hide', '--no-cd', '--command=post-install.bat'],
    { cwd: git, windowsHide: true, timeout: 60000 }, () => ok())
  p.on('error', () => ok())
})

/** mata o processo e os filhos (no Windows o kill só pega o pai) */
function matar(p) {
  if (!p || p.exitCode !== null || !p.pid) return
  if (win) spawn('taskkill', ['/pid', String(p.pid), '/T', '/F'], { windowsHide: true, stdio: 'ignore' }).on('error', () => p.kill())
  else p.kill()
}

/** `claude -p` à parte, sem ferramentas e sem sessão (nome, sugestões, por quê?, uso) */
async function perguntar(prompt, model) {
  await pronto
  return new Promise(ok => {
    const p = spawn(claude(), ['-p', '--model', model, '--tools', '', '--strict-mcp-config', '--setting-sources', '', '--no-session-persistence'],
      { cwd: os.tmpdir(), env: env({ BENTO_TITLE: '1' }), windowsHide: true })
    let out = ''
    p.stdout.setEncoding('utf8').on('data', d => { out += d })
    p.stderr.resume()
    p.on('error', () => ok(null))
    p.on('close', c => ok(c === 0 ? out : null))
    p.stdin.on('error', () => {})
    p.stdin.end(prompt)
  })
}

/** true/false, ou null se não deu pra saber */
async function logado() {
  await pronto
  return new Promise(ok => execFile(claude(), ['auth', 'status'], { env: env(), windowsHide: true, timeout: 30000 }, (_e, out) => {
    try { ok(!!JSON.parse(out).loggedIn) } catch { ok(null) }
  }))
}

function versao() {
  return new Promise(ok => execFile(claude(), ['--version'], { env: env(), windowsHide: true, timeout: 30000 }, (e, out) => ok(e ? null : out.trim().split(' ')[0])))
}

module.exports = { win, deps, home, claude, claudeDoPacote, env, pronto, matar, perguntar, logado, versao }
