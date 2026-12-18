const path = require('node:path')
const fs = require('node:fs')
const { app, BrowserWindow, ipcMain, dialog, shell, Notification, nativeTheme, nativeImage, Menu, session, screen } = require('electron')

app.setAppUserModelId('dev.kevyn.bento')
const prefs = require('./prefs') // antes do lock: define a pasta de dados
if (!app.requestSingleInstanceLock()) app.exit(0)

const amb = require('./ambiente')
const loja = require('./conversas')
const professor = require('./professor')
const ditado = require('./ditado')
const uso = require('./uso')
const terminal = require('./terminal')
const atualizar = require('./atualizar')
const clientes = require('./clientes')
const arquivo = require('./arquivo')
const zap = require('./zap')
const central = require('./central')

let janela, saindo = false
const UI = path.join(__dirname, '..', 'ui')
const manda = (c, d) => { for (const w of BrowserWindow.getAllWindows()) if (!w.isDestroyed()) w.webContents.send(c, d) }
const abrirLink = u => { if (/^https?:\/\//i.test(u)) shell.openExternal(u) }

function criar(html, op) {
  const w = new BrowserWindow({
    show: false, titleBarStyle: 'hidden', backgroundColor: nativeTheme.shouldUseDarkColors ? '#1d1512' : '#fffaf2',
    ...(amb.win ? { titleBarOverlay: { color: '#00000000', symbolColor: '#8a7768', height: 34 }, icon: path.join(UI, 'icone.png') } : {}),
    ...op, webPreferences: { preload: path.join(__dirname, 'preload.js'), spellcheck: false },
  })
  w.loadFile(path.join(UI, html))
  w.once('ready-to-show', () => { if (!process.env.BENTO_TESTE) w.show() })
  w.webContents.setWindowOpenHandler(({ url }) => { abrirLink(url); return { action: 'deny' } })
  w.webContents.on('will-navigate', e => e.preventDefault())
  return w
}

function abrirPrincipal() {
  if (janela) { if (janela.isMinimized()) janela.restore(); janela.show(); janela.focus(); return }
  let j = prefs.valores.janela
  // monitor que não existe mais: volta pro centro
  if (j && !screen.getAllDisplays().some(({ workArea: a }) => j.x < a.x + a.width - 80 && j.x + j.width > a.x + 80 && j.y >= a.y - 10 && j.y < a.y + a.height - 60)) j = null
  janela = criar('index.html', { width: 1180, height: 760, minWidth: 760, minHeight: 480, title: 'Bento', ...j })
  janela.on('focus', () => { janela.flashFrame(false); loja.visto() })
  janela.on('close', e => {
    if (!podeSair()) return e.preventDefault()
    prefs.mudar({ janela: janela.getNormalBounds() })
  })
  janela.on('closed', () => { janela = null; app.quit() })
}

function podeSair() {
  const partes = []
  if (loja.trabalhando) partes.push(loja.trabalhando === 1 ? '1 conversa trabalhando' : `${loja.trabalhando} conversas trabalhando`)
  if (terminal.ocupadas) partes.push(terminal.ocupadas === 1 ? '1 aba do terminal rodando' : `${terminal.ocupadas} abas do terminal rodando`)
  if (saindo || process.env.BENTO_TESTE || !partes.length) return true
  saindo = dialog.showMessageBoxSync(janela, { type: 'question', title: 'Bento', message: 'Fechar o Bento?', detail: `Ainda tem ${partes.join(' e ')}.`, buttons: ['Encerrar', 'Cancelar'], defaultId: 1, cancelId: 1, noLink: true }) === 0
  return saindo
}

// avisos do Windows
const avisos = new Map()
function aviso(id, titulo, corpo, clique) {
  if (!prefs.valores.notifyBanner || !Notification.isSupported()) return
  avisos.get(id)?.close()
  const n = new Notification({ title: titulo, body: corpo, silent: prefs.valores.finishSound })
  n.on('click', () => { abrirPrincipal(); clique() })
  n.on('close', () => { if (avisos.get(id) === n) avisos.delete(id) })
  avisos.set(id, n); n.show()
}
Object.assign(loja.ui, {
  mandar: manda,
  naFrente: () => !!janela?.isFocused(),
  avisar: ({ conv, titulo, corpo }) => { if (janela && !janela.isFocused()) janela.flashFrame(true); aviso(conv, titulo, corpo, () => loja.selecionar(conv)) },
  limparAviso: id => { avisos.get(id)?.close(); avisos.delete(id) },
  licao: l => { manda('licoes'); aviso('licao-' + l.id, 'Aprendeu: ' + l.conceitos.map(c => c.nome).slice(0, 3).join(', '), l.resumo, () => manda('trilha')) },
})

const modo = () => { const v = prefs.valores; nativeTheme.themeSource = v.darkMode === null ? v.mode : v.darkMode ? 'dark' : 'light' }
prefs.aoMudar(v => { modo(); manda('prefs', v) })
terminal.iniciar(criar)
terminal.aoLogar = async () => manda('login', await amb.logado())

const conv = f => (_e, id, ...a) => { const c = loja.achar(id); return c && f(c, ...a) }
const acoes = {
  tudo: () => ({ ...loja.tudo(), prefs: prefs.valores, home: amb.home, central: central.dados() }),
  pedir: (_e, t) => central.pedir(t),
  podeMandar: conv((c, edicao) => central.podeMandar(c, edicao)),
  continuar: conv(c => { if (c.respondeu) central.acordar(c, c.respondeu) }),
  separar: (_e, id) => central.separar(id),
  juntar: (_e, id) => central.juntar(id),
  limparCentral: () => central.limpar(),
  resumir: conv(c => c.resumir()),
  zapEstado: () => zap.estado(),
  zapConectar: () => zap.conectar(),
  zapDesconectar: () => zap.desconectar(),
  nova: () => loja.nova().id,
  selecionar: (_e, id) => loja.selecionar(id),
  concluir: (_e, id) => loja.concluir(id),
  apagar: (_e, id) => { loja.apagar(id) },
  desfazer: () => loja.desfazer(),
  enviar: conv((c, t, q) => c.enviar(t, q)),
  responder: conv((c, it, o) => c.responder(it, o)),
  interromper: conv(c => c.interromper()),
  coracao: conv((c, it, p) => c.coracao(it, p)),
  raciocinio: conv((c, e) => c.raciocinio(e)),
  renomear: conv((c, t) => { c.title = t; c.renamed = true; c.toca(); loja.salvar() }),
  agenteVisto: conv((c, id) => { const a = c.agents.find(a => a.id === id); if (a && a.status !== 'running') { a.seen = true; c.toca() } }),
  explicar: conv(async (c, it) => { const ok = await professor.explicar(c, it); loja.salvar(); return ok }),
  pasta: conv(async c => {
    const r = await dialog.showOpenDialog(janela, { properties: ['openDirectory'], defaultPath: c.cwd, buttonLabel: 'Usar pasta' })
    if (!r.canceled) c.usarPasta(r.filePaths[0])
  }),
  anexar: conv(async (c, pastas) => (await dialog.showOpenDialog(janela, { properties: [pastas ? 'openDirectory' : 'openFile', 'multiSelections'], defaultPath: c.cwd })).filePaths),
  mostrarPasta: conv(c => { shell.openPath(c.cwd) }),
  noTerminal: conv(c => {
    // a mesma sessão não pode andar em dois lugares
    if (c.state === 'working' || c.state === 'attention') return false
    c.parar(); terminal.abrir({ tipo: 'claude', cwd: c.cwd, sessao: c.sessionId }); return true
  }),
  prefs: (_e, p) => prefs.mudar(p),
  licoes: () => professor.licoes(),
  transcrever: (_e, wav) => ditado.transcrever(wav),
  link: (_e, u) => abrirLink(u),
  logado: () => amb.logado(),
  clientes: () => clientes.ler(),
  importarClientes: async () => {
    const r = await dialog.showOpenDialog(janela, { properties: ['openFile'], filters: [{ name: 'clientes.json', extensions: ['json'] }] })
    if (r.canceled) return null
    try { return clientes.importar(r.filePaths[0]) } catch { return false }
  },
  arquivadas: () => arquivo.listar(),
  retomar: (_e, id) => loja.retomar(id),
  apagarArquivada: (_e, id) => arquivo.tirar(id),
  procurarAtualizacao: () => app.isPackaged ? atualizar.procurar(app.getVersion()).catch(() => null) : null,
  atualizar: async () => {
    try {
      const dir = await atualizar.baixar(prefs.pasta)
      if (!podeSair()) return 'cancelado'
      atualizar.trocar(dir); app.quit()
      return 'ok'
    } catch (e) { console.error(e); return e.message }
  },
  versoes: async () => ({ app: app.getVersion(), claude: await amb.versao(), doPacote: amb.claudeDoPacote() }),
  uso: async () => {
    const out = await amb.perguntar('/usage', 'haiku'), sessao = uso.ler(out, 'Current session')
    return sessao && { sessao, semana: uso.ler(out, 'Current week (all models)'), lido: Date.now() }
  },
}
for (const [k, f] of Object.entries(acoes)) ipcMain.handle(k, f)

ipcMain.on('barra', (e, { tinta }) => { if (amb.win) BrowserWindow.fromWebContents(e.sender)?.setTitleBarOverlay({ color: '#00000000', symbolColor: tinta, height: 34 }) })
ipcMain.on('selo', (_e, { n, png }) => {
  if (amb.win) janela?.setOverlayIcon(n ? nativeImage.createFromDataURL(png) : null, n ? `${n} esperando você` : '')
})

app.on('second-instance', abrirPrincipal)
app.on('window-all-closed', () => app.quit())
app.on('before-quit', e => {
  if (!podeSair()) return e.preventDefault()
  saindo = true
})
app.on('will-quit', () => { loja.salvarJa(); loja.pararTudo(); zap.parar() })

app.whenReady().then(() => {
  if (amb.win) Menu.setApplicationMenu(null)
  modo()
  // só o microfone, e só pras telas do próprio Bento
  session.defaultSession.setPermissionRequestHandler((wc, p, ok) => ok((p === 'media' || p === 'clipboard-read' || p === 'clipboard-sanitized-write') && wc.getURL().startsWith('file:')))
  loja.carregar()
  central.iniciar(loja, manda)
  abrirPrincipal()
})
