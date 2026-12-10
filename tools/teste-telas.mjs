import { app, p, foto } from './teste-app.mjs'
const t = () => p.waitForTimeout(500)
await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows()[0].webContents.setBackgroundThrottling(false))
await p.waitForTimeout(4000)
await p.keyboard.press('Control+,'); await t(); await foto('a-ajustes'); await p.keyboard.press('Escape'); await t()
await p.keyboard.press('Control+Shift+L'); await t(); await foto('b-trilha'); await p.keyboard.press('Control+Shift+L'); await t()
await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows()[0].webContents.send('login', false)); await t()
await p.click('aside .cheio'); await t(); await foto('c-menu-login'); await p.keyboard.press('Escape'); await t()
// agentes falsos só na tela
await app.evaluate(({ BrowserWindow }) => {
  const i = (k, o) => ({ id: k, date: Date.now(), text: '', ...o }), d = Date.now()
  const w = BrowserWindow.getAllWindows()[0].webContents
  w.send('conversa', { id: 'x', title: 'Loja · selo da vitrine', sushiId: 'gunkan', cwd: '/x', pasta: 'LOJA-tema', state: 'attention', updated: d, unread: false, rodando: true, replies: [], commands: [], model: 'claude-opus-5-5',
    agents: [{ id: '1', name: 'Olha o tema', status: 'running', start: d - 65000, steps: [{ id: 'a', title: 'Leu base.css' }, { id: 'b', title: 'Procurou "selo"' }], tokens: 12000, toolUses: 2 }, { id: '2', name: 'Testa no celular', status: 'done', start: d - 90000, end: d, steps: [], summary: 'Tudo certo no celular', tokens: 0, toolUses: 1 }],
    mudou: [i('1', { kind: 'user', text: 'arruma o selo' }), i('2', { kind: 'tool', toolName: 'Edit', title: 'Editou selo.css', detail: 'C:\\temas\\selo.css', body: '-a{top:0}\n+a{top:8px}', finished: true, isError: false }),
      i('3', { kind: 'text', text: '## Pronto\n- subi o selo\n- prévia em https://exemplo.com.br/?preview_theme_id=123\n\n| Tela | Antes | Depois |\n|---|---|---|\n| PDP | 0 | 8px |\n\n```css\na { top: 8px }\n```' }), i('5', { kind: 'user', text: 'publica', quote: 'subi o selo' }),
      i('4', { kind: 'ask', title: 'Posso rodar esse comando?', detail: 'nuvemshop theme push', requestId: 'r', options: [{ label: 'Pode' }, { label: 'Sempre pode' }, { label: 'Não' }] })] })
  w.send('ordem', { ids: ['x'], selecionada: 'x' }); w.send('login', true)
})
await t(); await foto('d-conversa'); await p.keyboard.press('Control+Shift+M'); await t(); await p.click('.seg button:nth-child(2)'); await t(); await foto('e-agentes')
await app.close()
