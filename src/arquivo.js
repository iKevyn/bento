// Conversas arquivadas: um arquivo por conversa em arquivadas/, lido só quando a tela pede.
const fs = require('node:fs')
const path = require('node:path')
const prefs = require('./prefs')

const dir = () => path.join(prefs.pasta, 'arquivadas')
const arquivo = id => path.join(dir(), path.basename(id) + '.json')

module.exports = {
  guardar(s) {
    fs.mkdirSync(dir(), { recursive: true })
    fs.writeFileSync(arquivo(s.id) + '.tmp', JSON.stringify(s))
    fs.renameSync(arquivo(s.id) + '.tmp', arquivo(s.id))
  },
  ler(id) { try { return JSON.parse(fs.readFileSync(arquivo(id), 'utf8')) } catch { return null } },
  tirar(id) { fs.rmSync(arquivo(id), { force: true }) },
  listar() {
    let nomes = []
    try { nomes = fs.readdirSync(dir()).filter(n => n.endsWith('.json')) } catch {}
    return nomes.flatMap(n => {
      const s = this.ler(n.slice(0, -5))
      if (!s?.id) return []
      const pedidos = (s.items || []).filter(i => i.kind === 'user').slice(0, 5).map(i => i.text).join(' ').slice(0, 3000)
      return [{ id: s.id, title: s.title, sushiId: s.sushiId, quando: fs.statSync(arquivo(s.id)).mtimeMs, pedidos }]
    }).sort((a, b) => b.quando - a.quando)
  },
}
