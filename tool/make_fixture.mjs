// Builds test/fixtures/quran.json from two npm packages: quran-json (text and translation, CC BY 4.0)
// and quran-meta (pages and juz, MIT). Tests only: the app gets its text from Quranpedia.
//   node tool/make_fixture.mjs <quran-json>/dist <quran-meta>/dist
import { readFileSync, writeFileSync } from 'node:fs'
const [, , text, meta] = process.argv
const ar = JSON.parse(readFileSync(`${text}/quran.json`)), en = JSON.parse(readFileSync(`${text}/quran_en.json`))
const { findPage, findJuz } = await import(`${meta}/hafs.js`)
const out = ar.map((s, i) => {
  const verses = s.verses.map((v, n) => [v.text, findPage(s.id, v.id), findJuz(s.id, v.id), en[i].verses[n].translation])
  return { id: s.id, ar: s.name, en: s.transliteration, makki: s.type === 'meccan' ? 1 : 0, start: verses[0][1], end: verses.at(-1)[1], verses }
})
writeFileSync(new URL('../test/fixtures/quran.json', import.meta.url), JSON.stringify(out))
