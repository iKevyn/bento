const fs = require('node:fs')
const path = require('node:path')
const { app } = require('electron')

// BENTO_DATA_DIR: instância de teste com dados próprios
const pasta = process.env.BENTO_DATA_DIR || path.join(app.getPath('appData'), 'Bento')
fs.mkdirSync(pasta, { recursive: true })
if (process.env.BENTO_DATA_DIR || app.getPath('userData') !== pasta) app.setPath('userData', pasta)

/** grava inteiro ou não grava: queda no meio não corrompe o arquivo */
function gravar(nome, texto) {
  const f = path.join(pasta, nome)
  fs.writeFileSync(f + '.tmp', texto)
  fs.renameSync(f + '.tmp', f)
}
function ler(nome) { try { return JSON.parse(fs.readFileSync(path.join(pasta, nome), 'utf8')) } catch { return null } }

const padrao = {
  fontFamily: 'Cascadia Mono', fontSize: 14, themeId: 'bento', mode: 'system', darkMode: null, padding: 8,
  cursor: 'block', cursorBlink: false, skipPermissions: true, chrome: true, finishSound: false, notifyBanner: true,
  finishSoundName: 'levelup', messageSounds: true, soundVolume: 0.5, suggestReplies: true, chatZoom: 1,
  showSteps: true, mosaicAgents: false, janela: null, tutorialVisto: false, zap: false, sobeSozinho: false,
}
const valores = { ...padrao, ...ler('ajustes.json') }
const ouvintes = new Set()

module.exports = {
  pasta, gravar, ler, valores,
  mudar(p) {
    for (const k of Object.keys(p)) if (k in padrao) valores[k] = p[k]
    gravar('ajustes.json', JSON.stringify(valores, null, 2))
    ouvintes.forEach(f => f(valores))
  },
  aoMudar(f) { ouvintes.add(f) },
}
