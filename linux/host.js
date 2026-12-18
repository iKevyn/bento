// Ubuntu: roda o mesmo src/main.js do Windows em Node puro, com um "electron" mínimo.
// A casca em Rust (src-tauri) mostra as telas e repassa as mensagens por linhas JSON em stdin/stdout.
const Module = require('node:module')
const path = require('node:path')
const fs = require('node:fs')
const os = require('node:os')
const { execFile, spawn } = require('node:child_process')
const readline = require('node:readline')

const raiz = path.join(__dirname, '..')
const manda = o => process.stdout.write(JSON.stringify(o) + '\n')
console.log = (...a) => process.stderr.write(a.join(' ') + '\n') // stdout é só do protocolo
const acoes = new Map(), ouvintes = new Map(), eventos = new Map()
const emite = (n, ...a) => (eventos.get(n) || []).forEach(f => f(...a))
const escuta = (m, n, f) => m.set(n, [...(m.get(n) || []), f])
let focada = true, janela

const xdg = alvo => spawn('xdg-open', [alvo], { detached: true, stdio: 'ignore' }).on('error', () => {}).unref()
class BrowserWindow {
  constructor() {
    this.ev = new Map(); janela = this
    this.webContents = { send: (c, d) => manda({ ev: c, d }), setWindowOpenHandler() {}, on() {}, getURL: () => 'file://bento' }
  }
  static getAllWindows() { return janela ? [janela] : [] }
  static fromWebContents() { return janela }
  on(n, f) { escuta(this.ev, n, f) }
  once() {}
  loadFile() {}
  show() {}
  focus() {}
  restore() {}
  flashFrame() {}
  setOverlayIcon() {}
  setTitleBarOverlay() {}
  isMinimized() { return false }
  isDestroyed() { return false }
  isFocused() { return focada }
  getNormalBounds() { return null }
}
class Notification {
  static isSupported() { return true }
  constructor(o) { this.o = o }
  on() {}
  close() {}
  show() { execFile('notify-send', ['-a', 'Bento', '--', this.o.title, this.o.body || ''], () => {}) }
}
/** o seletor de arquivos é o do próprio Ubuntu (zenity) */
function escolher(_janela, o = {}) {
  const a = ['--file-selection', '--separator=\n']
  if (o.properties?.includes('openDirectory')) a.push('--directory')
  if (o.properties?.includes('multiSelections')) a.push('--multiple')
  if (o.defaultPath) a.push('--filename=' + o.defaultPath + '/')
  return new Promise(ok => execFile('zenity', a, (e, out) => ok({ canceled: !!e, filePaths: e ? [] : out.split('\n').filter(Boolean) })))
}
const config = process.env.XDG_CONFIG_HOME || path.join(os.homedir(), '.config')
const electron = {
  app: {
    getPath: () => config, setPath() {}, setAppUserModelId() {}, getVersion: () => require(path.join(raiz, 'package.json')).version,
    requestSingleInstanceLock: () => true, isPackaged: false, whenReady: () => Promise.resolve(),
    on: (n, f) => escuta(eventos, n, f), exit: c => process.exit(c), quit: () => sair(),
  },
  BrowserWindow, Notification,
  ipcMain: { handle: (n, f) => acoes.set(n, f), on: (n, f) => ouvintes.set(n, f) },
  dialog: { showOpenDialog: escolher, showMessageBoxSync: () => 0 },
  shell: { openExternal: xdg, openPath: xdg },
  nativeTheme: { themeSource: 'system', shouldUseDarkColors: false },
  nativeImage: { createFromDataURL: () => null },
  Menu: { setApplicationMenu() {} },
  session: { defaultSession: { setPermissionRequestHandler() {} } },
  screen: { getAllDisplays: () => [] },
}
const carrega = Module._load
Module._load = function (pedido, pai, ...r) {
  if (pedido === 'electron') return electron
  // o terminal do Windows usa node-pty; aqui abre o terminal do sistema
  if (pedido === './terminal' && pai?.filename?.startsWith(path.join(raiz, 'src'))) return carrega.call(this, path.join(__dirname, 'terminal.js'), pai, ...r)
  return carrega.call(this, pedido, pai, ...r)
}

let saindo = false
function sair() { if (saindo) return; saindo = true; emite('will-quit'); setTimeout(() => process.exit(0), 200) }

require(path.join(raiz, 'src', 'main.js'))

readline.createInterface({ input: process.stdin }).on('line', async l => {
  let m
  try { m = JSON.parse(l) } catch { return }
  if (m.foco !== undefined) { focada = m.foco; if (m.foco) (janela?.ev.get('focus') || []).forEach(f => f()); return }
  if (process.env.BENTO_LOG_PONTE) process.stderr.write('chamada ' + m.c + '\n')
  if (m.id === undefined) return ouvintes.get(m.c)?.({ sender: null }, ...m.a)
  try { manda({ id: m.id, r: (await acoes.get(m.c)({ sender: null }, ...m.a)) ?? null }) } catch (e) { process.stderr.write(String(e.stack || e) + '\n'); manda({ id: m.id, erro: String(e.message || e) }) }
}).on('close', sair)
process.on('SIGTERM', sair)
