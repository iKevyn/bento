// Áudio → texto no próprio PC: whisper-cli + modelo small, em português.
const fs = require('node:fs')
const path = require('node:path')
const { spawn } = require('node:child_process')
const amb = require('./ambiente')

const VOCAB = 'Claude, Bento, Shopify, Nuvemshop, Yampi, tema, deploy, commit, push.'
const pasta = path.join(amb.deps, 'whisper')
const bin = amb.win ? path.join(pasta, 'whisper-cli.exe') : '/opt/homebrew/bin/whisper-cli'

/** o wav vai num arquivo temporário dentro da pasta do whisper e entra por nome relativo (modelo também):
 * usuário do Windows com acento no nome não quebra. (-f - lia o áudio mas o texto saía vazio no stdout) */
exports.transcrever = wav => new Promise(ok => {
  if (!fs.existsSync(bin)) return ok(null)
  const nome = `fala-${process.pid}-${Date.now()}.wav`
  let cwd = pasta
  try { fs.writeFileSync(path.join(pasta, nome), Buffer.from(wav)) } catch { // pasta sem escrita (instalação por máquina): vai pro temp
    cwd = require('node:os').tmpdir()
    try { fs.writeFileSync(path.join(cwd, nome), Buffer.from(wav)) } catch { return ok(null) }
  }
  const modelo = cwd === pasta ? 'ggml-small-q5_1.bin' : path.join(pasta, 'ggml-small-q5_1.bin')
  const p = spawn(bin, ['-m', modelo, '-l', 'pt', '-nt', '-np', '-t', String(Math.max(2, Math.min(8, require('node:os').cpus().length - 2))), '--prompt', VOCAB, '-f', nome],
    { cwd, windowsHide: true })
  let out = ''
  const fim = r => { fs.rm(path.join(cwd, nome), { force: true }, () => {}); ok(r) }
  p.stdout.setEncoding('utf8').on('data', d => { out += d })
  p.stderr.resume()
  p.on('error', () => fim(null))
  p.on('close', () => fim(out.split(/\r?\n/).map(l => l.trim()).filter(l => l && !l.startsWith('[')).join(' ').trim())) // [Música], [BLANK_AUDIO]…
})
