// Copies the site's words into the app, so both say the same thing. Run with the path of the site's src/i18n/strings.js.
import { pathToFileURL } from "node:url";
import { writeFileSync, copyFileSync } from "node:fs";
copyFileSync(process.argv[2], "/tmp/site-strings.mjs");
const { strings } = await import(pathToFileURL("/tmp/site-strings.mjs"));
const skip = /^(admin|adminIntro|notForYou.*|people|editor|administrator|findPerson|noPerson|photoTotal|editPhoto|feature|unfeature|hide|unhide|photoFocus|removePhoto|fromCommons.*|bringIn|fromFile|photoAuthor|photoLicense|photoSource|upload|licenseRefused|translations|translationsIntro|translationsSetup.*|filterTranslations|showAll|showNoSource|showHidden|noSource|englishDefault|noTranslation|noSuchFile|install|installBody|withGoogle|or|onYouTube|watchOnYouTube|skip|crashed|reload|mainNav|goHome|notFound.*|madeBy|volume|mute|unmute|accountsOff|copyFailed)$/;
const q = (s) => "'" + s.replace(/\\/g, "\\\\").replace(/'/g, "\\'").replace(/\$/g, "\\$") + "'";
const rows = Object.entries(strings).filter(([k]) => !skip.test(k)).map(([k, [en, ar]]) => `  ${q(k)}: (${q(en)}, ${q(ar)}),`);
writeFileSync("lib/ui/core/site_strings.dart", `// Made by tool/strings_from_site.mjs from the site's own words. Don't edit by hand.\nconst siteStrings = <String, (String, String)>{\n${rows.join("\n")}\n};\n`);
console.log(rows.length);
