const { contextBridge, ipcRenderer, webUtils } = require('electron')
contextBridge.exposeInMainWorld('bento', {
  chamar: (c, ...a) => ipcRenderer.invoke(c, ...a),
  mandar: (c, d) => ipcRenderer.send(c, d),
  ouvir: (c, f) => { ipcRenderer.on(c, (_e, d) => f(d)) },
  caminho: f => webUtils.getPathForFile(f),
  win: process.platform === 'win32',
})
