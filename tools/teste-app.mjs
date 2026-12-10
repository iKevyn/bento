// abre o app escondido com dados de teste e fotografa as telas. Uso: node tools/teste-app.mjs <pasta> [executável]
import { _electron } from 'playwright-core'
import fs from 'node:fs'
import path from 'node:path'
const dir = path.resolve(process.argv[2]), exe = process.argv[3]
const app = await _electron.launch({ ...(exe ? { executablePath: exe, args: [] } : { args: ['.'] }), env: { ...process.env, BENTO_TESTE: '1', BENTO_DATA_DIR: path.join(dir, 'dados') } })
await app.evaluate(({ app }) => app.dock?.hide())
const p = await app.firstWindow()
p.on('console', m => console.log('[tela]', m.text())); p.on('pageerror', e => console.log('[ERRO]', e.stack))
await p.waitForSelector('.conv', { timeout: 20000 })
const foto = async (n, i = 0) => {
  await new Promise(r => setTimeout(r, 600))
  const b = await app.evaluate(async ({ BrowserWindow }, t) => (await BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes(t)).webContents.capturePage()).toPNG().toString('base64'), i ? 'terminal.html' : 'index.html')
  fs.writeFileSync(path.join(dir, n + '.png'), Buffer.from(b, 'base64'))
}
export { app, p, foto, dir }
