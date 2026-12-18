// junta as telas do Windows em linux/web com a ponte do Tauri
import fs from 'node:fs'
import path from 'node:path'
const aqui = import.meta.dirname, web = path.join(aqui, 'web')
fs.rmSync(web, { recursive: true, force: true })
fs.cpSync(path.join(aqui, '..', 'ui'), web, { recursive: true })
fs.copyFileSync(path.join(aqui, 'ponte-ui.js'), path.join(web, 'ponte-ui.js'))
const f = path.join(web, 'index.html')
fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace(/<meta http-equiv="Content-Security-Policy"[^>]*>\n?/, '').replace('<script type="module"', '<script src="ponte-ui.js"></script><script type="module"'))
// sem a barra de título do Windows por cima
fs.appendFileSync(path.join(web, 'estilo.css'), '\n.linux .opcoes { right: 10px } .linux .arrasta { display: none }\n')
console.log('linux/web pronto')
