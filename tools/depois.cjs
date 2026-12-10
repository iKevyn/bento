// copia deps/ inteira pro pacote: o filtro do electron-builder pula arquivos (node_modules, .git*)
// fala-*.wav = áudio temporário do ditado/testes, nunca vai pro instalador
const fs = require('node:fs'), path = require('node:path')
exports.default = async ({ appOutDir }) => fs.cpSync(path.join(__dirname, '..', 'deps'), path.join(appOutDir, 'resources', 'deps'),
  { recursive: true, verbatimSymlinks: true, filter: f => !/^fala-.*\.wav$/i.test(path.basename(f)) })
