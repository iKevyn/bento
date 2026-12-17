// Botão Atualizar: baixa só o código novo (app.asar) da release windows-vX.Y.Z e troca no lugar.
// Dependências (deps/, node-pty, Electron) não mudam por aqui: mudou uma delas, é instalador novo.
const path = require('node:path')
const { createHash } = require('node:crypto')
const { spawn } = require('node:child_process')

const LISTA = 'https://api.github.com/repos/iKevyn/bento/releases?per_page=20'
const num = v => v.split('.').map(Number)
const maior = (a, b) => { const x = num(a), y = num(b); for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] > y[i]; return false }

/** a maior versão acima da instalada que traga bento-X.Y.Z.asar com sha256 */
function escolher(releases, atual) {
  let melhor = null
  for (const r of releases || []) {
    const v = /^windows-v(\d+\.\d+\.\d+)$/.exec(r.tag_name)?.[1]
    if (!v || r.draft || !maior(v, melhor?.versao || atual)) continue
    const a = r.assets?.find(a => a.name === `bento-${v}.asar`)
    if (a?.digest?.startsWith('sha256:')) melhor = { versao: v, url: a.browser_download_url, sha: a.digest.slice(7) }
  }
  return melhor
}

// roda fora do Bento (o próprio Electron como node): espera fechar, troca o arquivo e reabre
const TROCA = `const fs = require('original-fs'), { spawn } = require('node:child_process')
const [pid, novo, destino, exe] = process.argv.slice(2)
const vivo = () => { try { process.kill(+pid, 0); return true } catch { return false } }
let n = 0
const tenta = () => {
  if (++n < 120 && vivo()) return setTimeout(tenta, 500)
  try { fs.copyFileSync(destino, destino + '.antigo'); fs.copyFileSync(novo, destino) }
  catch (e) {
    if (n < 160) return setTimeout(tenta, 500)
    try { fs.copyFileSync(destino + '.antigo', destino) } catch {}
  }
  const env = { ...process.env }; delete env.ELECTRON_RUN_AS_NODE
  spawn(exe, [], { detached: true, stdio: 'ignore', env }).unref()
}
tenta()
`

let achada = null
async function procurar(atual) {
  const r = await fetch(LISTA, { headers: { Accept: 'application/vnd.github+json', 'User-Agent': 'Bento' } })
  if (!r.ok) throw new Error('GitHub respondeu ' + r.status)
  achada = escolher(await r.json(), atual)
  return achada?.versao || null
}

async function baixar(pasta) {
  const fs = require('original-fs') // o fs do Electron trata .asar como pasta
  const r = await fetch(achada.url)
  if (!r.ok) throw new Error('download falhou: ' + r.status)
  const dados = Buffer.from(await r.arrayBuffer())
  if (createHash('sha256').update(dados).digest('hex') !== achada.sha) throw new Error('arquivo veio diferente do publicado')
  const dir = path.join(pasta, 'atualizacao')
  fs.mkdirSync(dir, { recursive: true })
  fs.writeFileSync(path.join(dir, 'novo.bin'), dados)
  fs.writeFileSync(path.join(dir, 'trocar.js'), TROCA)
  return dir
}

/** chamar logo antes de sair */
function trocar(dir) {
  spawn(process.execPath, [path.join(dir, 'trocar.js'), String(process.pid), path.join(dir, 'novo.bin'),
    path.join(process.resourcesPath, 'app.asar'), process.execPath],
  { detached: true, stdio: 'ignore', windowsHide: true, env: { ...process.env, ELECTRON_RUN_AS_NODE: '1' } }).unref()
}

module.exports = { escolher, procurar, baixar, trocar }
