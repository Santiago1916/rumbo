// Deja el proyecto del reloj apuntando a un ambiente. DevEco no tiene variables para esto en lite wearable.
//   node watch/tools/configure.mjs development|production
//   node watch/tools/configure.mjs development --check   falla si los archivos no corresponden
import { readFileSync, writeFileSync } from 'node:fs'

const name = process.argv[2]
const check = process.argv.includes('--check')
if (name !== 'development' && name !== 'production') {
  console.error('Uso: configure.mjs development|production [--check]')
  process.exit(2)
}
const root = new URL('../', import.meta.url)
const main = new URL('entry/src/main/', root)
const environment = JSON.parse(readFileSync(new URL(`environments/${name}.json`, root), 'utf8'))
const { watchPackage, phonePackage, phoneFingerprint, appName } = environment

let stale = 0
const update = (path, change) => {
  const file = new URL(path, main)
  let before = ''
  try { before = readFileSync(file, 'utf8') } catch { /* se crea */ }
  const after = change(before)
  if (after === before) return
  stale++
  if (check) console.error(`${path} no corresponde a ${name}`)
  else writeFileSync(file, after)
}
const json = (edit) => (text) => {
  const value = JSON.parse(text)
  edit(value)
  return JSON.stringify(value, null, 2) + '\n'
}

update('config.json', json((config) => {
  config.app.bundleName = watchPackage
  config.module.metaData.customizeData = [
    { name: 'supportLists', value: `${phonePackage}:${phoneFingerprint}`, extra: '' }
  ]
}))
update('resources/base/element/string.json', json((strings) => {
  strings.string.find((s) => s.name === 'app_name').value = appName
}))
update('js/MainAbility/common/environment.js', () =>
  `// Generado por tools/configure.mjs (${name}): no editar a mano.
export var PHONE_PACKAGE = '${phonePackage}'
export var PHONE_FINGERPRINT = '${phoneFingerprint}'
`)

if (check && stale) process.exit(1)
console.log(`Reloj en ${name}: ${watchPackage}`)
