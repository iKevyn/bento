// Baixa e monta tudo que vai dentro do instalador (deps/). Versões e checksums fixos.
// Uso: npm run deps   (no Mac precisa do 7zz: brew install sevenzip)
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import fs from 'node:fs'
import path from 'node:path'
import { pipeline } from 'node:stream/promises'
import { Readable } from 'node:stream'

const raiz = path.resolve(import.meta.dirname, '..')
const baixados = path.join(raiz, 'baixados'), deps = path.join(raiz, 'deps')

const itens = [
  { nome: 'claude', arq: 'claude.tgz', alg: 'sha512', enc: 'base64',
    url: 'https://registry.npmjs.org/@anthropic-ai/claude-code-win32-x64/-/claude-code-win32-x64-2.1.337.tgz',
    soma: 'UL6I9L06tdtIB0hULFTJjqzE0JMtvi03sNb0KVKTiqO/UrRKVsDlUEjSDZQ1Y5k9459i74V2GpXo9VtMZEAoaw==' },
  { nome: 'git', arq: 'git.7z.exe', alg: 'sha256', enc: 'hex',
    url: 'https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.2/PortableGit-2.56.1.2-64-bit.7z.exe',
    soma: '61c3b2828a05e801c8b0f70abfd6df3d8af8c25dfd117d96aadb28f6f326f391' },
  { nome: 'node', arq: 'node.zip', alg: 'sha256', enc: 'hex',
    url: 'https://nodejs.org/dist/v26.14.0/node-v26.14.0-win-x64.zip',
    soma: '3a86e25cddbf8d669289f91130c59ba6b0d4a0f4726a5a1d85f26ea50806920c' },
  { nome: 'whisper', arq: 'whisper.zip', alg: 'sha256', enc: 'hex',
    url: 'https://github.com/ggml-org/whisper.cpp/releases/download/b5907/whisper-bin-x64.zip',
    soma: 'ecca07b277d943e9b9f4712856a144b857271a6b333104e511e1988e80db582b' },
  { nome: 'msvc', arq: 'msvc.zip', alg: 'sha256', enc: 'hex', // DLLs do Visual C++ que o whisper pede
    url: 'https://files.pythonhosted.org/packages/c2/6e/7ba5696e9d8c1bcb01352f06e441497c308e84f75aba598400646ab31ca7/msvc_runtime-14.51.36231-cp313-cp313-win_amd64.whl',
    soma: 'f3c3ac4f733a774f6ae209567e533bfde6f72dc1c10977733bfe09ce01e5b624' },
  { nome: 'modelo', arq: 'ggml-small-q5_1.bin', alg: 'sha1', enc: 'hex',
    url: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin',
    soma: '6fe57ddcfdd1c6b07cdcc73aaf620810ce5fc771' },
]

async function soma(f, alg, enc) {
  const h = createHash(alg)
  for await (const b of fs.createReadStream(f)) h.update(b)
  return h.digest(enc)
}

fs.mkdirSync(baixados, { recursive: true })
for (const i of itens) {
  const f = path.join(baixados, i.arq)
  if (!fs.existsSync(f)) {
    console.log('baixando', i.nome)
    const r = await fetch(i.url)
    if (!r.ok) throw new Error(`${i.nome}: HTTP ${r.status}`)
    await pipeline(Readable.fromWeb(r.body), fs.createWriteStream(f + '.parcial'))
    fs.renameSync(f + '.parcial', f)
  }
  if (await soma(f, i.alg, i.enc) !== i.soma) throw new Error(`${i.nome}: checksum não bate, apaga ${f} e roda de novo`)
  console.log('ok', i.nome)
}

const de = n => path.join(baixados, itens.find(i => i.nome === n).arq)
const nova = n => { const d = path.join(deps, n); fs.rmSync(d, { recursive: true, force: true }); fs.mkdirSync(d, { recursive: true }); return d }
const sz = (...a) => execFileSync('7zz', a, { stdio: ['ignore', 'ignore', 'inherit'] })
const achar = (d, n) => fs.readdirSync(d, { recursive: true }).map(x => path.join(d, x)).find(x => path.basename(x).toLowerCase() === n)

for (const n of ['claude']) {
  const t = nova('_tmp'), d = nova(n)
  execFileSync('tar', ['-xzf', de(n), '-C', t])
  fs.copyFileSync(achar(t, n + '.exe'), path.join(d, n + '.exe'))
}
sz('x', '-y', '-o' + nova('git'), de('git'))
{
  const t = nova('_tmp'); sz('x', '-y', '-o' + t, de('node'))
  fs.rmSync(path.join(deps, 'node'), { recursive: true, force: true })
  fs.renameSync(path.join(t, 'node-v26.14.0-win-x64'), path.join(deps, 'node'))
}
{
  const d = nova('whisper'); let t = nova('_tmp'); sz('x', '-y', '-o' + t, de('whisper'))
  const origem = path.dirname(achar(t, 'whisper-cli.exe'))
  for (const f of fs.readdirSync(origem)) if (f === 'whisper-cli.exe' || /^(whisper|ggml).*\.dll$/i.test(f)) fs.copyFileSync(path.join(origem, f), path.join(d, f))
  t = nova('_tmp'); sz('x', '-y', '-tzip', '-o' + t, de('msvc'))
  for (const f of ['msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll', 'vcomp140.dll']) fs.copyFileSync(achar(t, f), path.join(d, f))
  fs.copyFileSync(de('modelo'), path.join(d, 'ggml-small-q5_1.bin'))
}
fs.rmSync(path.join(deps, '_tmp'), { recursive: true, force: true })
console.log('deps/ pronto')
