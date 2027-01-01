// Static API, crawlable language pages, sitemap, robots.txt and llms*.txt, all from the data the pages already hold.
// Run from the repository root after changing any figure: node tools/make-geo.mjs
import fs from 'node:fs';
import assert from 'node:assert';

const BASE = 'https://tanguy-salmon.github.io/Low-Go-Fast/', REPO = 'https://github.com/Tanguy-SALMON/Low-Go-Fast';
const read = (f) => fs.readFileSync(f, 'utf8');
const page = read('language.html'), home = read('index.html');
const js = page.slice(page.indexOf("'use strict';", page.indexOf('<script>')), page.indexOf('const params = new URLSearchParams'));
const { SPEED, SIZE, LINKS, TAGLINE, VERSION, INFO } = new Function(js + '; return { SPEED, SIZE, LINKS, TAGLINE, VERSION, INFO };')();
const AGENT = new Function('return ' + home.slice(home.indexOf('[', home.indexOf('const AGENT = ')), home.indexOf('\n];', home.indexOf('const AGENT = ')) + 2))();
const version = read('fx.js').match(/SITE_VERSION = '([^']+)'/)[1];
const today = new Date().toISOString().slice(0, 10);

const ADDED = ['Gleam', 'Elixir', 'OCaml', 'MoonBit', 'TypeScript', 'Python'];
const NOTES = {
  V: ['Speed is V master running v2/. Source lines, binary size, memory, build time and agent figures come from the first run (v/, custom flags).'],
  Grace: ['Its compiler errors and attempts depend on coding choices: 24 attempts are a per-file test loop, and diagnostic probes, excluded, held 35 more compiler errors.'],
  Sweat: ['Its agent hand-tuned two loops, a step the others were not asked to take: these times are those of a tuned program.'],
};
const ranked = SPEED.filter((r) => !r[4]).sort((a, b) => a[1] - b[1] || a[0].localeCompare(b[0]));
const caveats = [
  'One agent and one run per language: agent figures describe this run, not a law.',
  'Agent figures for Gleam, Elixir, OCaml, MoonBit, TypeScript and Python come from claude-opus-5-5; the others from claude-opus-5-6. They are not strictly comparable.',
  'Speeds come from separate sessions on the same Apple M1, each with a C control. Programs were built on an Apple M5.',
  'Tool calls of the first run and of Sweat count the final answer; those of the six added languages and of Grace do not.',
  'Speed is the production build: the strongest optimisation that keeps safety checks. compute_s_debug_1_thread is the build with optimisation off (the same build for languages that have one). Size, memory and build time are those of the production builds, measured again on 30 December 2026 where the build changed.',
];
const languages = ranked.map(([name, t1, t8, debug], i) => {
  const [, lines = null, kb = null, mb = null, build = null] = SIZE.find((r) => r[0] === name) ?? [];
  const a = AGENT.find((r) => r[0] === name), slug = INFO[name][0], tag = TAGLINE[name];
  return {
    name, slug, version: VERSION[name], tagline: tag[tag.use],
    speed: { rank_1_thread: 1 + ranked.filter((r) => r[1] < t1).length, of: ranked.length, compute_s_1_thread: t1, compute_s_8_threads: t8, compute_s_debug_1_thread: debug },
    size: { source_lines: lines, binary_kb: kb, memory_mb: mb, clean_build_s: build },
    agent: a ? { model: ADDED.includes(name) ? 'claude-opus-5-5' : 'claude-opus-5-6', effort: 'medium', output_tokens: a[1], thinking_tokens: a[2], tool_calls: a[3], wall_min: a[4], model_min: a[5], requests: a[6], tries: a[7], attempts: a[8], failed: a[9], compiler_errors: a[10], compiler_errors_is_lower_bound: ['Objective-C', 'Blood'].includes(name), first_identical_output_try: a[11], cache_read_tokens: a[12] } : null,
    notes: NOTES[name] ?? [],
    build_command: INFO[name][2], build_note: INFO[name][3],
    links: LINKS[name].map(([label, url]) => ({ label, url })),
    urls: { page: `${BASE}lang/${slug}.html`, interactive: `${BASE}language.html?l=${slug}`, json: `${BASE}api/v1/languages/${slug}.json`, source: `${REPO}/tree/main/${INFO[name][1][0][0]}`, source_zip: `${BASE}sources/${slug}.zip` },
  };
});
assert.equal(languages.length, 20);
assert.equal(languages.filter((l) => l.agent).length, AGENT.length);

const write = (f, s) => { fs.mkdirSync(f.split('/').slice(0, -1).join('/') || '.', { recursive: true }); fs.writeFileSync(f, s); };
const json = (f, o) => write(f, JSON.stringify(o, null, 2) + '\n');
const meta = { name: 'Go Low Go Fast', description: 'One candle backtest written in 20 programming languages by AI agents, output byte-identical, timed on an Apple M1.', version, updated: today, lower_is_better: true, caveats };

json('api/v1/index.json', { ...meta, endpoints: { languages: BASE + 'api/v1/languages.json', language: BASE + 'api/v1/languages/{slug}.json', openapi: BASE + 'api/v1/openapi.json', raw_measurements: BASE + 'results.json' }, slugs: languages.map((l) => l.slug) });
json('api/v1/languages.json', { ...meta, languages });
for (const l of languages) json(`api/v1/languages/${l.slug}.json`, { updated: today, caveats, ...l });
const get = (summary, parameters) => ({ get: { summary, ...(parameters && { parameters }), responses: { 200: { description: 'JSON', content: { 'application/json': {} } } } } });
json('api/v1/openapi.json', { openapi: '3.1.0', info: { title: 'Go Low Go Fast API', version: '1', description: 'Static, read-only JSON files. No key, no rate limit of its own.' }, servers: [{ url: BASE + 'api/v1' }], paths: {
  '/index.json': get('Endpoints, slugs and caveats'), '/languages.json': get('Every language, fastest first'),
  '/languages/{slug}.json': get('One language', [{ name: 'slug', in: 'path', required: true, schema: { type: 'string', enum: languages.map((l) => l.slug) } }]) } });

const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
const na = (v, unit = '') => v == null ? 'n/a' : v.toLocaleString('en') + unit;
const rows = (l) => [
  ['Version', l.version], ['Speed rank, 1 thread', `${l.speed.rank_1_thread} of ${l.speed.of}`], ['Compute time, 1 thread', na(l.speed.compute_s_1_thread, ' s')], ['Compute time, 8 threads', na(l.speed.compute_s_8_threads, ' s')],
  ['Peak memory', na(l.size.memory_mb, ' MB')], ['Binary size', na(l.size.binary_kb, ' KB')], ['Source lines', na(l.size.source_lines)], ['Clean build', na(l.size.clean_build_s, ' s')],
  ...(l.agent ? [['Agent model', `${l.agent.model}, ${l.agent.effort}`], ['Agent output tokens', na(l.agent.output_tokens)], ['Agent tool calls', na(l.agent.tool_calls)], ['Agent wall time', na(l.agent.wall_min, ' min')], ['Compiler errors', na(l.agent.compiler_errors) + (l.agent.compiler_errors_is_lower_bound ? '+' : '')]] : [['Agent figures', 'not recorded']]),
  ...l.notes.map((n) => ['Note', n]),
  ['Build command', l.build_command],
];
for (const l of languages) {
  const title = `${l.name} for AI agents: speed, size and agent effort · Go Low Go Fast`;
  const desc = `${l.name} ranks ${l.speed.rank_1_thread} of ${l.speed.of} on speed (${l.speed.compute_s_1_thread} s). ${l.tagline}`;
  write(`lang/${l.slug}.html`, `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title><meta name="description" content="${esc(desc)}"><link rel="canonical" href="${l.urls.page}">
<link rel="alternate" type="application/json" href="${l.urls.json}">
<style>body{font:15px/1.6 system-ui,sans-serif;max-width:640px;margin:40px auto;padding:0 16px;color:#1d1d1f}th{text-align:left;padding-right:24px;font-weight:500;color:#666}a{color:#b34700}</style></head>
<body><p><a href="../">Go Low Go Fast</a></p>
<h1>${esc(l.name)}</h1><p><strong>${esc(l.tagline)}</strong></p>
<table>${rows(l).map(([k, v]) => `<tr><th>${esc(k)}</th><td>${esc(v)}</td></tr>`).join('')}</table>
<p><a href="../language.html?l=${l.slug}">Charts and comparison</a> · <a href="../api/v1/languages/${l.slug}.json">JSON</a> · <a href="${l.urls.source}">Source</a></p>
<ul>${l.links.map((x) => `<li><a href="${esc(x.url)}">${esc(x.label)}</a></li>`).join('')}</ul>
<h2>Read with care</h2><ul>${caveats.map((c) => `<li>${esc(c)}</li>`).join('')}</ul>
<h2>All languages</h2><p>${languages.map((o) => `<a href="${o.slug}.html">${esc(o.name)}</a>`).join(' · ')}</p></body></html>
`);
}

const paths = ['', 'ranking.html', 'language.html', 'test.html', 'reproduce.html', 'plugins.html', 'tips.html', ...languages.map((l) => `lang/${l.slug}.html`)];
write('sitemap.xml', `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${paths.map((p) => `  <url><loc>${BASE}${p}</loc><lastmod>${today}</lastmod></url>`).join('\n')}\n</urlset>\n`);
const bots = ['*', 'GPTBot', 'OAI-SearchBot', 'ChatGPT-User', 'ClaudeBot', 'Claude-User', 'Claude-SearchBot', 'PerplexityBot', 'Google-Extended', 'Applebot-Extended', 'CCBot'];
write('robots.txt', bots.map((b) => `User-agent: ${b}\nAllow: /\n`).join('\n') + `\nSitemap: ${BASE}sitemap.xml\n`);

const line = (l) => `${l.speed.rank_1_thread}. [${l.name}](${l.urls.page}): ${l.speed.compute_s_1_thread} s / ${l.speed.compute_s_8_threads} s. ${l.tagline}`;
const head = `# Go Low Go Fast\n\n> ${meta.description} Lower is better. Updated ${today}.\n\n## Ranking (compute seconds, 1 thread / 8 threads)\n\n${languages.map(line).join('\n')}\n\n## Read with care\n\n${caveats.map((c) => '- ' + c).join('\n')}\n\n`;
const data = `## Data\n\n- [API index](${BASE}api/v1/index.json)\n- [All languages, JSON](${BASE}api/v1/languages.json)\n- [OpenAPI](${BASE}api/v1/openapi.json)\n- [Raw measurements](${BASE}results.json)\n- [Test specification](${BASE}SPEC.md)\n- [Build details](${BASE}RESULTS-DETAILS.md)\n- [Candles](${BASE}candles.zip)\n- [Source repository](${REPO})\n- [Full text](${BASE}llms-full.txt)\n- [Tips and tricks](${BASE}tips.md)\n\n## Skills (one page per language, for an LLM)\n\n${fs.readdirSync(new URL('../skills/', import.meta.url)).sort().map((f) => `- [${f.slice(0, -3)}](${BASE}skills/${f})`).join('\n')}\n`;
write('llms.txt', head + data);
write('llms-full.txt', head + languages.map((l) => `## ${l.name}\n\n${rows(l).map(([k, v]) => `- ${k}: ${v}`).join('\n')}\n${l.links.map((x) => `- ${x.label}: ${x.url}`).join('\n')}\n`).join('\n') + '\n' + data);
write('.nojekyll', '');
write('404.html', `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="robots" content="noindex"><title>Not found · Go Low Go Fast</title></head><body style="font:15px/1.6 system-ui,sans-serif;margin:40px"><h1>Page not found</h1><p><a href="/Low-Go-Fast/">Home</a> · <a href="/Low-Go-Fast/sitemap.xml">Sitemap</a> · <a href="/Low-Go-Fast/llms.txt">llms.txt</a></p></body></html>\n`);
console.log('ok', languages.length, 'languages', paths.length, 'urls');
