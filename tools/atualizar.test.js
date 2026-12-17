const test = require('node:test'), assert = require('node:assert')
const { escolher } = require('../src/atualizar')
const rel = (v, digest = 'sha256:ab') => ({ tag_name: 'windows-v' + v, assets: [{ name: `bento-${v}.asar`, digest, browser_download_url: 'u' + v }] })
test('pega a maior versão acima da instalada', () => assert.equal(escolher([rel('1.1.0'), rel('1.10.0'), rel('1.2.0')], '1.1.0').versao, '1.10.0'))
test('nada novo, sem sha ou release do Mac: não oferece', () => {
  assert.equal(escolher([rel('1.1.0')], '1.1.0'), null)
  assert.equal(escolher([rel('1.2.0', null)], '1.1.0'), null)
  assert.equal(escolher([{ ...rel('9.0.0'), tag_name: 'mac-v9.0.0' }], '1.1.0'), null)
})
