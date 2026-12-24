// Builds test/fixtures/quran.json from two npm packages: quran-json (text and translation, CC BY 4.0)
// and quran-meta (pages and juz, MIT). Tests only: the app gets its text from Quranpedia.
//   node tool/make_fixture.mjs <quran-json>/dist <quran-meta>/dist
import { readFileSync, writeFileSync } from 'node:fs'
const [, , text, meta] = process.argv
const ar = JSON.parse(readFileSync(`${text}/quran.json`)), en = JSON.parse(readFileSync(`${text}/quran_en.json`))
const { findPage, findJuz } = await import(`${meta}/hafs.js`)
// quran-json writes the three open tanwin with older code points. Quranpedia uses the current ones,
// which are the ones the font draws.
const current = { '\u0657': '\u08f0', '\u065e': '\u08f1', '\u0656': '\u08f2' }
const recode = (t) => t.replace(/[\u0656\u0657\u065e]/g, (c) => current[c])
const out = ar.map((s, i) => {
  const verses = s.verses.map((v, n) => [recode(v.text), findPage(s.id, v.id), findJuz(s.id, v.id), en[i].verses[n].translation])
  return { id: s.id, ar: s.name, en: s.transliteration, makki: s.type === 'meccan' ? 1 : 0, start: verses[0][1], end: verses.at(-1)[1], verses }
})
writeFileSync(new URL('../test/fixtures/quran.json', import.meta.url), JSON.stringify(out))
