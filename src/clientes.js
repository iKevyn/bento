// Logo e cor do cliente (porte do Etiqueta.swift). clientes.json + logos/ na pasta de dados, fora do app.
const fs = require('node:fs')
const path = require('node:path')
const prefs = require('./prefs')

function ler() {
  const lista = prefs.ler('clientes.json')
  if (!Array.isArray(lista)) return []
  return lista.map(({ nome, apelidos, cor, logo }) => {
    let img = null
    if (logo) try {
      const f = path.join(prefs.pasta, 'logos', path.basename(logo))
      const tipo = { '.png': 'png', '.jpg': 'jpeg', '.jpeg': 'jpeg', '.webp': 'webp', '.svg': 'svg+xml' }[path.extname(f).toLowerCase()]
      if (tipo) img = `data:image/${tipo};base64,` + fs.readFileSync(f).toString('base64')
    } catch {}
    return { nome, apelidos: apelidos || [nome], cor: /^#[0-9a-f]{6}$/i.test(cor) ? cor : null, logo: img }
  })
}

/** copia o clientes.json escolhido e a pasta logos/ que estiver ao lado */
function importar(arquivo) {
  const lista = JSON.parse(fs.readFileSync(arquivo, 'utf8'))
  if (!Array.isArray(lista)) throw new Error('não é uma lista de clientes')
  const logos = path.join(path.dirname(arquivo), 'logos')
  if (fs.existsSync(logos)) fs.cpSync(logos, path.join(prefs.pasta, 'logos'), { recursive: true })
  prefs.gravar('clientes.json', JSON.stringify(lista, null, 2))
  return ler()
}

module.exports = { ler, importar }
