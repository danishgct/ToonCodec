// Compares ToonCodec with the official TOON reference implementation on random input.
//
//   npm install --prefix /tmp/toon-reference --ignore-scripts @toon-format/toon@4.4.0
//   swift build --package-path Benchmarks -c release
//   node Scripts/differential.mjs /tmp/toon-reference [cases] [seed]

import { execFileSync, spawnSync } from 'node:child_process'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

const [reference, caseCount = '20000', seedText = '1'] = process.argv.slice(2)
const { encode, decode } = await import(
  pathToFileURL(join(resolve(reference), 'node_modules/@toon-format/toon/dist/index.mjs')))
const benchmarks = join(import.meta.dirname, '../Benchmarks')
const bin = execFileSync('swift', ['build', '--package-path', benchmarks, '-c', 'release', '--show-bin-path'])
  .toString().trim()

// mulberry32
let state = Number(seedText)
function random() {
  state = (state + 0x6d2b79f5) | 0
  let t = Math.imul(state ^ (state >>> 15), 1 | state)
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296
}
const below = n => Math.floor(random() * n)
const pick = items => items[below(items.length)]

const strings = ['', 'a', 'Ada', 'hello world', ' lead', 'trail ', '\ttab', 'a,b', 'a|b', 'a\tb', 'x:y', '-', '- a',
  '-1', '05', '+1', '1e5', '42', '.5', '1.', 'true', 'null', 'False', '#c', 'a#', '[]', '[1]: x', '{a}', '"q"',
  'back\\slash', 'line\nbreak', '\r', '\u0001', '\u007f', '\u00a0', 'é', 'e\u0301', '\ufeffx', '世界', '👋',
  '1_000', 'NaN', '\u2028', 'a\u0301,b']
const keys = ['id', 'name', 'a', 'b', 'c.d', '_x', 'my-key', 'two words', '', 'x:y', '[k]', '{k}', 'é', 'e\u0301',
  '#k', '- k', '"k"', 'a,b', 'a|b', '__proto__', 'constructor']
const numbers = [0, 1, -1, 42, 3.14, -0.5, 1e6, 1e20, 1e21, 1.5e300, 1e-6, 1e-7, 5e-324, 0.1, 123456789012345680000,
  9007199254740991, -2.5e-9, 1.7976931348623157e308]

function primitive() {
  switch (below(5)) {
    case 0: return null
    case 1: return random() < 0.5
    case 2: return random() < 0.5 ? pick(numbers) : (random() - 0.5) * 10 ** (below(40) - 15)
    default: return pick(strings)
  }
}
const define = (object, key, value) =>
  Object.defineProperty(object, key, { value, enumerable: true, configurable: true, writable: true })
function object(depth, size = below(4)) {
  const result = {}
  for (let i = 0; i < size; i++) define(result, pick(keys), value(depth - 1))
  return result
}
// Values with a shared shape, so that tables are common.
function shape(depth) {
  const result = new Map()
  for (let i = 0; i <= below(3); i++) result.set(pick(keys), depth > 0 && random() < 0.3 ? shape(depth - 1) : null)
  return result
}
function fill(template) {
  const entries = [...template]
  if (random() < 0.2) entries.reverse()
  const result = {}
  for (const [key, nested] of entries) {
    define(result, key, nested ? fill(nested) : random() < 0.02 ? value(1) : primitive())
  }
  return result
}
function value(depth) {
  if (depth <= 0) return primitive()
  switch (below(7)) {
    case 0: return primitive()
    case 1: return Array.from({ length: below(4) }, primitive)
    case 2: return Array.from({ length: below(4) }, () => value(depth - 1))
    case 3: { const s = shape(2); return Array.from({ length: 1 + below(3) }, () => fill(s)) }
    case 4: {
      const s = shape(2), result = {}
      for (let i = 0; i < 1 + below(4); i++) define(result, pick(keys), fill(s))
      return result
    }
    default: return object(depth)
  }
}

const fragments = [' ', '  ', '\t', '\n', '\r\n', '\n\n', ':', ': ', ',', '|', '-', '- ', '[', ']', '{', '}', '[]',
  '[2]', '[1]:', '[2:]', '{a,b}', '"', '\\', '\\u0041', '\\ud83d', '#', '\n#c\n', '\n  # c\n', '0', '1', 'a',
  'null', '\ufeff', 'é']
function mutate(text) {
  for (let i = 0; i <= below(3); i++) {
    const at = below(text.length + 1)
    switch (below(6)) {
      case 0: text = text.slice(0, at) + pick(fragments) + text.slice(at); break
      case 1: text = text.slice(0, at) + text.slice(at + 1 + below(3)); break
      case 2: text = text.slice(0, at) + pick(fragments) + text.slice(at + 1); break
      default: {
        const lines = text.split('\n'), line = below(lines.length)
        switch (below(5)) {
          case 0: lines.splice(line, 1); break
          case 1: lines.splice(line, 0, lines[line]); break
          case 2: lines[line] = '  ' + lines[line]; break
          case 3: lines[line] = lines[line].replace(/^ {1,2}/, ''); break
          default: lines.splice(line, 0, pick(['', '  ', '# c', '\t', 'a: 1', '- 1', '1,2']))
        }
        text = lines.join('\n')
      }
    }
  }
  return text.toWellFormed()
}

const cases = []
for (let i = 0; i < Number(caseCount); i++) {
  const data = value(4)
  const delimiter = pick([',', '\t', '|'])
  const indentSize = pick([1, 2, 2, 3, 4])
  const toon = encode(data, { delimiter, indentSize })
  cases.push({ request: { operation: 'encode', input: JSON.stringify(data), delimiter, indentSize }, expected: toon })
  for (const input of [toon, mutate(toon)]) {
    for (const isStrict of [true, false]) {
      let expected
      try { expected = { value: JSON.parse(JSON.stringify(decode(input, { indentSize, strict: isStrict }))) } }
      catch (error) { expected = { error: String(error) } }
      cases.push({ request: { operation: 'decode', input, indentSize, isStrict }, expected })
    }
  }
}

const result = spawnSync(join(bin, 'toon-differential'), {
  input: cases.map(item => JSON.stringify(item.request)).join('\n') + '\n', maxBuffer: 1 << 30 })
if (result.status !== 0) throw new Error(`toon-differential failed: ${result.signal ?? result.stderr}`)
const responses = result.stdout.toString().trimEnd().split('\n').map(line => JSON.parse(line))
if (responses.length !== cases.length) throw new Error('toon-differential did not answer every request')

// Numbers beyond binary64 are outside the reference's numeric domain, so it returns their text as a string.
// ToonCodec returns the exact number. TOON §4 permits both.
function equal(actual, expected) {
  if (typeof expected === 'string' && actual === Number(expected) && !Number.isFinite(actual)) return true
  if (actual === null || expected === null || typeof actual !== 'object' || typeof expected !== 'object') {
    return Object.is(actual, expected)
  }
  if (Array.isArray(actual) !== Array.isArray(expected)) return false
  const keys = Object.keys(actual)
  return keys.length === Object.keys(expected).length
    && keys.every(key => Object.hasOwn(expected, key) && equal(actual[key], expected[key]))
}
// 1. The reference does not detect a repeated empty field name, which TOON §14.2 requires in strict mode.
// 2. ToonCodec rejects exponents beyond ±10^9, its documented numeric domain (§4).
const isKnownDeviation = (request, response) =>
  (request.isStrict && response.error?.startsWith('The field list repeats the field ""'))
  || response.error?.startsWith('The exponent of the number is out of range')

let failures = 0, errors = 0, deviations = 0
cases.forEach(({ request, expected }, index) => {
  const response = responses[index]
  let same
  if (request.operation === 'encode') same = response.output === expected
  else if (expected.error) { same = response.error !== undefined; errors++ }
  // Key order is not compared, because JavaScript objects move integer-like keys to the front.
  else same = response.output !== undefined && equal(JSON.parse(response.output), expected.value)
  if (!same && isKnownDeviation(request, response)) { deviations++; return }
  if (!same && failures++ < 10) console.log(JSON.stringify({ request, expected, response }, null, 1))
})
console.log(`${cases.length} comparisons (${errors} rejected by the reference), ${deviations} known deviations, ${failures} differences`)
process.exitCode = failures ? 1 : 0
