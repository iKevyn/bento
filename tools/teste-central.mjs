// Central de ponta a ponta no app escondido, com claude e banco falsos. Uso: node tools/teste-central.mjs <pasta>
import fs from 'node:fs'
import path from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import assert from 'node:assert'
const dir = path.resolve(process.argv[2]), dados = path.join(dir, 'dados'), casa = path.join(dir, 'casa')
fs.rmSync(dados, { recursive: true, force: true })
fs.mkdirSync(path.join(dados, 'whatsapp'), { recursive: true }); fs.mkdirSync(path.join(casa, '.local', 'bin'), { recursive: true })
fs.rmSync(path.join(casa, '.local', 'bin', 'claude'), { force: true })
fs.writeFileSync(path.join(casa, '.local', 'bin', 'claude'), `#!/bin/sh\nFALSO_DADOS="${dados}" exec "${process.execPath}" --no-warnings "${path.resolve('tools/claude-falso.mjs')}" "$@"\n`, { mode: 0o755 })
fs.writeFileSync(path.join(dados, 'ajustes.json'), JSON.stringify({ tutorialVisto: true, skipPermissions: false, chrome: false, notifyBanner: false, messageSounds: false }))
const db = new DatabaseSync(path.join(dados, 'whatsapp', 'wa.db'))
db.exec(`CREATE TABLE messages (chat_jid TEXT, id TEXT, sender_jid TEXT, from_me INTEGER, ts INTEGER, type TEXT, text TEXT, push_name TEXT, transcript TEXT, PRIMARY KEY (chat_jid, id));
CREATE TABLE drafts (id INTEGER PRIMARY KEY, chat_jid TEXT, text TEXT, status TEXT, created_at INTEGER, sent_at INTEGER); CREATE TABLE kv (k TEXT PRIMARY KEY, v TEXT)`)
process.env.HOME = casa
const { app, p, foto } = await (async () => {
  const { _electron } = await import('playwright-core')
  const app = await _electron.launch({ args: ['.'], env: { ...process.env, BENTO_TESTE: '1', BENTO_DATA_DIR: dados, HOME: casa } })
  await app.evaluate(({ app, BrowserWindow }) => { app.dock?.hide() })
  const p = await app.firstWindow()
  p.on('pageerror', e => console.log('[ERRO]', e.stack)); p.on('console', m => m.type() === 'error' && console.log('[tela]', m.text()))
  await p.waitForSelector('.bolhas', { timeout: 20000 })
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows()[0].webContents.setBackgroundThrottling(false))
  const foto = async n => { await p.waitForTimeout(700); const b = await app.evaluate(async ({ BrowserWindow }) => (await BrowserWindow.getAllWindows()[0].webContents.capturePage()).toPNG().toString('base64')); fs.writeFileSync(path.join(dir, n + '.png'), Buffer.from(b, 'base64')) }
  return { app, p, foto }
})()
try {
  await p.fill('.centralCampo textarea', 'pede o ok do banner da Loja Exemplo'); await p.keyboard.press('Enter')
  await p.waitForSelector('.bolha', { timeout: 15000 }); await p.waitForFunction(() => document.querySelector('.fala')?.textContent === 'Posso mandar?', null, { timeout: 15000 })
  await foto('1-bolhas'); console.log('ok distribuiu e pede o ok')
  await p.click('.bolhaBt'); await p.waitForSelector('.falta textarea'); await foto('2-cartao')
  assert(!(await p.textContent('.cartaoConv .msgs')).includes('[[central'), 'marca apareceu')
  await p.click('.falta .pri')
  await p.waitForFunction(() => document.querySelector('.fala')?.textContent === 'Esperando', null, { timeout: 15000 })
  assert.equal(db.prepare('SELECT status FROM drafts WHERE id=1').get().status, 'enviado')
  assert.equal(await p.locator('.cartaoConv .balao.ask').count(), 0, 'perguntou de novo depois do Pode mandar')
  console.log('ok Pode mandar enviou sem perguntar de novo'); await foto('3-esperando')
  await p.keyboard.press('Escape'); await p.waitForSelector('.cartaoConv', { state: 'detached' })
  db.prepare("INSERT INTO messages (chat_jid, id, from_me, ts, type, text) VALUES ('5500000000000@s.whatsapp.net','a',0,?,'conversation','aprovado!')").run(Math.floor(Date.now() / 1000) - 30)
  await p.waitForFunction(() => document.querySelector('.fala')?.textContent === 'Preciso de ti', null, { timeout: 30000 })
  await foto('4-vigia'); console.log('ok vigia acordou a conversa')
  await p.click('.recado'); await foto('5-central'); await p.click('.recado')
  await p.click('.opcoes'); await foto('6-menu'); await p.click('text=Conectar WhatsApp'); await foto('7-zap')
  const args = fs.readFileSync(path.join(dados, 'falso-args.log'), 'utf8')
  assert(args.includes('--append-system-prompt') && args.includes('"sonnet"'), 'faltou regra ou modelo')
  console.log('ok tudo')
} finally { await app.close() }
