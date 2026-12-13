// Сборка презентации «КРОХИ» одним файлом (без интернета), страницы питча и pitch.md.
//   node pitch/deck/build.mjs          — презентация + питч
//   node pitch/deck/build.mjs --pdf    — ещё и PDF через Edge (для формы загрузки)
// Цифры на слайде «Как сделано» считаются из репозитория при каждой сборке.
import { readFileSync, writeFileSync, mkdirSync, existsSync, readdirSync } from 'node:fs';
import { dirname, join, extname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { execFileSync } from 'node:child_process';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = join(HERE, '..', '..'), GAME = join(ROOT, 'game'), ART = join(ROOT, 'art'), PITCH = join(ROOT, 'pitch');
const pitch = JSON.parse(readFileSync(join(HERE, 'pitch.json'), 'utf8'));

// ── Цифры из репозитория
const walk = (dir, ext, skip = []) => {
  let out = [];
  for (const f of readdirSync(dir, { withFileTypes: true })) {
    const p = join(dir, f.name);
    if (f.isDirectory()) { if (!f.name.startsWith('.') && !skip.includes(f.name)) out = out.concat(walk(p, ext, skip)); }
    else if (f.name.endsWith(ext)) out.push(p);
  }
  return out;
};
const lines = (files) => files.reduce((n, f) => n + readFileSync(f, 'utf8').split('\n').length, 0);
const gd = walk(GAME, '.gd', ['tools', 'addons']);
const py = walk(ART, '.py');
const audioSrc = readFileSync(join(ART, 'build_audio.py'), 'utf8');
const synth = new Set([...audioSrc.matchAll(/write\(\s*["']([\w-]+)["']/g)].map((m) => m[1]));
const wavs = readdirSync(join(GAME, 'assets', 'audio')).filter((f) => f.endsWith('.wav')).map((f) => f.slice(0, -4));
const STATS = {
  gdLines: lines(gd), gdFiles: gd.length, gens: py.length, pyLines: lines(py),
  sounds: wavs.filter((n) => synth.has(n) || /^(step|xylo)_\d+$/.test(n)).length,
  shaders: walk(GAME, '.gdshader').length, tests: pitch.stats.tests,
};
STATS.gdK = Math.round(STATS.gdLines / 1000);
console.log('цифры:', JSON.stringify(STATS));
const fill = (t) => t.replace(/\{(\w+)\}/g, (m, k) => (STATS[k] != null ? String(STATS[k]).replace(/\B(?=(\d{3})+(?!\d))/g, ' ') : m));
pitch.slides.forEach((s) => { s.parts = s.parts.map(fill); });

// ── Тайминг: слова → секунды спокойным темпом + клики + передача слова (+ телепорт 1 → 2)
const words = (t) => (t.match(/[\p{L}\p{N}]+(?:[-–][\p{L}\p{N}]+)*/gu) || []).length;
let t = 0, prevWho = null, totalWords = 0, fastT = 0;
const hook = pitch.hook || null;
pitch.slides.forEach((s, k) => {
  const hs = k === 0 && hook ? hook.sec : 0, tp = k === 1 ? 2 : 0;
  const w = s.parts.reduce((n, p) => n + words(p), 0), clicks = s.parts.length;
  const hand = prevWho && prevWho !== s.who ? pitch.handoffSec : 0;
  const sec = hs + tp + (w / pitch.wpmCalm) * 60 + clicks * pitch.clickSec + hand;
  s.words = w; s.start = Math.round(t); t += sec; s.end = Math.round(t); s.sec = Math.round(sec);
  fastT += hs + tp + (w / pitch.wpmFast) * 60 + clicks * pitch.clickSec + hand;
  totalWords += w; prevWho = s.who;
});
pitch.totalWords = totalWords; pitch.calmSec = Math.round(t); pitch.fastSec = Math.round(fastT);
const mmss = (sec) => `${Math.floor(sec / 60)}:${String(Math.round(sec % 60)).padStart(2, '0')}`;
console.log(`питч: ${totalWords} слов · спокойно ${mmss(pitch.calmSec)} · бодро ${mmss(pitch.fastSec)} · запас ${mmss(pitch.limitSec - pitch.calmSec)}`);
pitch.slides.forEach((s) => console.log(`  ${s.id} ${pitch.people[s.who].name.padEnd(9)} ${String(s.words).padStart(3)} слов  ${mmss(s.start)}–${mmss(s.end)}`));

// ── Встраиваемое: шрифты, кадры, видео, звуки
const MIME = { '.jpg': 'image/jpeg', '.png': 'image/png', '.webp': 'image/webp' };
const b64 = (p) => readFileSync(p).toString('base64');
const findImg = (n) => {
  for (const d of [join(HERE, 'shots'), join(HERE, 'media')]) for (const e of ['.jpg', '.png', '.webp']) { const p = join(d, n + e); if (existsSync(p)) return p; }
  throw new Error(`нет картинки ${n}`);
};
let html = readFileSync(join(HERE, 'src.html'), 'utf8');
const imgNames = new Set([...html.matchAll(/data-(?:img|poster)="([\w-]+)"/g)].map((m) => m[1]));
['Iskra', 'Stella', 'Volt'].forEach((n) => { imgNames.add(`h_${n}`); imgNames.add(`r_${n}`); });
const IMGS = Object.fromEntries([...imgNames].map((n) => { const p = findImg(n); return [n, `data:${MIME[extname(p)]};base64,${b64(p)}`]; }));
const VIDEOS = ['g_intro.mp4', 'g_loop.mp4', 'g_loop2.mp4', 'g_point.mp4', 'g_tp_in.mp4', 'g_tp_out.mp4',
  ...['Iskra', 'Stella', 'Volt'].flatMap((n) => [`h_${n}_cheer.webm`, `h_${n}_loop.webm`])];
const SOUNDS = readdirSync(join(HERE, 'media', 'sfx')).filter((f) => f.endsWith('.mp3')).map((f) => `sfx/${f}`);
const MEDIA = Object.fromEntries([...VIDEOS, ...SOUNDS].map((f) => [f, b64(join(HERE, 'media', f))]));
const FONTS = `@font-face { font-family: "Montserrat Black"; src: url(data:font/ttf;base64,${b64(join(GAME, 'assets', 'fonts', 'Montserrat-Black.ttf'))}) format("truetype"); font-weight: 900; font-display: block; }
@font-face { font-family: "Inter"; src: url(data:font/woff2;base64,${b64(join(GAME, 'assets', 'fonts', 'Inter.woff2'))}) format("woff2"); font-weight: 100 900; font-display: block; }`;
const safe = (o) => JSON.stringify(o).replace(/</g, '\\u003c');
const notes = { people: pitch.people, hook, limitSec: pitch.limitSec,
  slides: pitch.slides.map(({ id, who, parts, cues, start, end }) => ({ id, who, parts, cues, start, end })) };

html = html.replace('/*FONTS*/', () => FONTS)
  .replace('/*MEDIA*/{}', () => JSON.stringify(MEDIA))
  .replace('/*IMGS*/{}', () => safe(IMGS))
  .replace('/*NOTES*/null', () => safe(notes))
  .replace('/*STATS*/null', () => safe(STATS));
for (const k of ['/*FONTS*/', '/*MEDIA*/', '/*IMGS*/', '/*NOTES*/', '/*STATS*/']) if (html.includes(k)) throw new Error(`не заменено ${k}`);

const deck = `<!doctype html>\n<html lang="ru">\n<head>\n<meta charset="utf-8">\n<meta name="viewport" content="width=device-width, initial-scale=1">\n${html}\n</html>\n`;
const DECK = join(PITCH, 'КРОХИ_презентация.html');
writeFileSync(DECK, deck);
console.log(`презентация: ${(deck.length / 1048576).toFixed(1)} МБ · картинок ${imgNames.size} · видео ${VIDEOS.length} · звуков ${SOUNDS.length}`);

// ── Страница питча: речь слово в слово, клики, тайминг, вопросы жюри (для репетиции, открывается и с телефона)
const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const P = pitch.people;
const segs = pitch.slides.map((s) => `<span class="seg" style="flex:${s.sec};background:${P[s.who].color}" title="${esc(s.title)}">${s.id.slice(1)}</span>`).join('') +
  `<span class="seg spare" style="flex:${Math.max(1, pitch.limitSec - pitch.calmSec)}">запас</span>`;
const blocks = pitch.slides.map((s, k) => {
  const p = P[s.who];
  const parts = s.parts.map((txt, i) => {
    const opt = (s.optional || []).filter((o) => o.after === i).map((o) => `<p class="opt"><b>Если опережаем:</b> ${esc(o.text)}</p>`).join('');
    const cue = s.cues?.[i] ? `<span class="cue">на экране: ${esc(s.cues[i])}</span>` : '';
    return `${i > 0 ? '<span class="click">клик</span>' : ''}<p class="say">${esc(txt)}</p>${cue}${opt}`;
  }).join('');
  const hk = k === 0 && hook ? `<div class="hook"><p class="hk-who">${esc(hook.who)} — до первого слова</p><p class="hk">${esc(hook.text)}</p><p class="hk-how">${esc(hook.how)}</p></div>` : '';
  return `<article class="blk" id="b${k}" data-start="${s.start}" data-end="${s.end}">
  <div class="side"><p class="num">${k + 1}</p><p class="when">${mmss(s.start)}–${mmss(s.end)}</p><p class="meta">${s.words} слов · ${s.parts.length > 1 ? `${s.parts.length - 1} клик. внутри` : 'без кликов'}</p><p class="crit">${esc(s.criteria)}</p></div>
  <div class="main"><p class="who" style="--c:${p.color}"><span>${k + 1}</span>${esc(p.name)} · ${esc(s.title)}</p>${hk}${parts}
  <span class="click next">${k === 0 ? 'клик — телепорт на слайд 2 (один раз, ждать 2 секунды)' : k < pitch.slides.length - 1 ? 'клик — следующий слайд' : 'стоп: вопросы жюри'}</span>
  ${s.cut ? `<p class="cut"><b>Если опаздываем:</b> ${esc(s.cut)}</p>` : ''}</div></article>`;
}).join('\n');
const roles = Object.entries(P).map(([key, p]) => {
  const mine = pitch.slides.filter((s) => s.who === key);
  const w = mine.reduce((n, s) => n + s.words, 0), sec = mine.reduce((n, s) => n + s.sec, 0);
  return `<div class="role" style="--c:${p.color}"><b>${esc(p.name)}</b><span>${esc(p.role)}</span><span>слайды ${mine.map((s) => s.id.slice(1)).join(', ')} · ${w} слов · ≈ ${mmss(sec)}</span></div>`;
}).join('');
const qa = pitch.qa.map((q) => `<details><summary><span class="qwho" style="--c:${P[q.who].color}">${esc(P[q.who].name)}</span>${esc(q.q)}</summary><p>${esc(q.a)}</p></details>`).join('');
const check = pitch.checklist.map((c) => `<li>${esc(c)}</li>`).join('');
const page = `<!doctype html>
<html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Питч «КРОХИ» — 5 минут</title>
<style>
${FONTS.replace(/src: url\(data:font\/ttf[^)]*\) format\("truetype"\); /, 'src: local("Montserrat Black"), local("Arial Black"); ')}
:root { color-scheme: dark; --bg: #120b23; --card: #1b1033; --ink: #fff6e6; --ink2: #cfc4e2; --ink3: #8f82ab; --line: #33224f; --accent: #ffb53d; --warn: #ffb53d; --bad: #ff5c4d;
  --sans: "Inter", "Segoe UI", Arial, sans-serif; --head: "Montserrat Black", "Arial Black", sans-serif; }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--ink); font: 400 17px/1.55 var(--sans); }
.wrap { max-width: 1060px; margin: 0 auto; padding: 28px 16px 80px; }
h1 { font: 900 42px/1.05 var(--head); margin: 0; }
h2 { font: 900 28px/1.1 var(--head); margin: 40px 0 14px; }
.sub { color: var(--ink2); margin: 8px 0 0; max-width: 66ch; }
.stats { display: flex; flex-wrap: wrap; gap: 12px; margin-top: 20px; }
.stat { background: var(--card); border: 1px solid var(--line); border-radius: 14px; padding: 12px 16px; min-width: 150px; }
.stat b { display: block; font: 900 28px/1.1 var(--head); font-variant-numeric: tabular-nums; }
.stat span { color: var(--ink2); font-size: 14px; }
.bar { display: flex; height: 34px; border-radius: 10px; overflow: hidden; margin-top: 18px; border: 1px solid var(--line); }
.bar .seg { display: grid; place-items: center; color: #1a0f2e; font: 800 15px/1 var(--sans); min-width: 0; }
.bar .seg.spare { background: repeating-linear-gradient(-45deg, var(--card) 0 8px, var(--line) 8px 16px); color: var(--ink2); }
.roles { display: grid; grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); gap: 12px; margin-top: 14px; }
.role { background: var(--card); border: 1px solid var(--line); border-left: 6px solid var(--c); border-radius: 12px; padding: 12px 14px; }
.role b { display: block; font: 900 20px/1.2 var(--head); }
.role span { display: block; color: var(--ink2); font-size: 15px; }
.watch { position: sticky; top: 0; z-index: 5; display: flex; flex-wrap: wrap; gap: 10px; align-items: center; margin: 24px 0 8px; padding: 12px 14px; border-radius: 14px; background: var(--card); border: 1px solid var(--line); box-shadow: 0 8px 24px rgba(0,0,0,.3); }
.watch .t { font: 900 32px/1 var(--head); font-variant-numeric: tabular-nums; min-width: 96px; }
.watch .hint { color: var(--ink2); font-size: 15px; flex: 1; min-width: 180px; }
.watch.late .t { color: var(--warn); } .watch.over .t { color: var(--bad); }
button { font: 800 15px/1 var(--sans); padding: 11px 16px; border-radius: 10px; border: 1px solid var(--line); background: var(--bg); color: var(--ink); cursor: pointer; }
button.pri { background: var(--accent); border-color: var(--accent); color: #1a0f2e; }
.blk { display: grid; grid-template-columns: 150px minmax(0, 1fr); gap: 20px; background: var(--card); border: 1px solid var(--line); border-radius: 18px; padding: 18px; margin-top: 14px; transition: box-shadow .3s, border-color .3s; }
.blk.now { border-color: var(--accent); box-shadow: 0 0 0 3px rgba(255,181,61,.35); }
.num { margin: 0; font: 900 56px/1 var(--head); color: var(--accent); }
.when { font: 900 20px/1.2 var(--head); margin: 8px 0 0; font-variant-numeric: tabular-nums; }
.meta, .crit { margin: 2px 0 0; color: var(--ink2); font-size: 14px; }
.crit { color: var(--accent); }
.who { margin: 0 0 6px; font: 800 15px/1.2 var(--sans); letter-spacing: .06em; text-transform: uppercase; color: var(--c); display: flex; gap: 10px; align-items: center; }
.who span { display: inline-grid; place-items: center; width: 28px; height: 28px; border-radius: 50%; background: var(--c); color: #1a0f2e; letter-spacing: 0; }
.say { margin: 4px 0; font-size: 21px; line-height: 1.5; }
.cue { display: block; color: var(--ink3); font-size: 14px; margin: -2px 0 4px; }
.click { display: inline-block; margin: 6px 0; padding: 3px 10px; border-radius: 20px; font: 800 13px/1.4 var(--sans); letter-spacing: .06em; text-transform: uppercase; color: var(--accent); border: 1.5px solid var(--accent); }
.click.next { color: var(--ink2); border-color: var(--line); margin-top: 10px; }
.opt { margin: 6px 0; padding: 8px 12px; border: 1.5px dashed var(--line); border-radius: 10px; color: var(--ink2); font-size: 16px; }
.hook { margin: 4px 0 10px; padding: 12px 16px; border-radius: 14px; border: 2px solid var(--warn); background: rgba(255,181,61,.12); }
.hook .hk-who { margin: 0; font: 800 13px/1.3 var(--sans); letter-spacing: .08em; text-transform: uppercase; color: var(--warn); }
.hook .hk { margin: 2px 0 0; font: 900 26px/1.2 var(--head); }
.hook .hk-how { margin: 6px 0 0; color: var(--ink2); font-size: 16px; }
.cut { margin: 10px 0 0; padding: 8px 12px; border-radius: 10px; background: rgba(255,181,61,.12); font-size: 16px; }
details { background: var(--card); border: 1px solid var(--line); border-radius: 12px; padding: 12px 16px; margin-top: 8px; }
summary { cursor: pointer; font-weight: 800; font-size: 18px; }
details p { margin: 8px 0 0; }
.qwho { display: inline-block; margin-right: 10px; padding: 2px 8px; border-radius: 8px; background: var(--c); color: #1a0f2e; font-size: 13px; }
.box { background: var(--card); border: 1px solid var(--line); border-radius: 14px; padding: 14px 18px; }
.box li { margin: 6px 0; }
kbd { display: inline-block; padding: 0 7px; border-radius: 6px; border: 1px solid var(--line); background: var(--bg); font: 800 14px/1.6 var(--sans); }
@media (max-width: 680px) { .blk { grid-template-columns: 1fr; } h1 { font-size: 32px; } .say { font-size: 19px; } }
</style></head><body>
<div class="wrap">
  <h1>Питч «КРОХИ» — 5 минут</h1>
  <p class="sub">NIS GameJam 2026, защита 14.12: питч 5 минут + 3 минуты вопросов. Каждый блок ниже — слово в слово, с кликами: картинка на слайде идёт ровно за речью. Имена и распределение слайдов — предложение, поменяйте в pitch.json и пересоберите.</p>
  <div class="stats">
    <div class="stat"><b>${totalWords}</b><span>слов на троих</span></div>
    <div class="stat"><b>${mmss(pitch.calmSec)}</b><span>спокойно, ${pitch.wpmCalm} слов/мин, с кликами</span></div>
    <div class="stat"><b>${mmss(pitch.fastSec)}</b><span>бодро, ${pitch.wpmFast} слов/мин</span></div>
    <div class="stat"><b>${mmss(pitch.limitSec - pitch.calmSec)}</b><span>запас до ${mmss(pitch.limitSec)}</span></div>
  </div>
  <div class="bar" aria-label="План по времени">${segs}</div>
  <div class="roles">${roles}</div>
  <div class="watch" id="watch"><span class="t" id="wt">0:00</span><button class="pri" id="wgo">Старт</button><button id="wreset">Сброс</button><span class="hint" id="whint">Репетиция: «Старт» на первом слове. Блок, где вы должны быть по плану, подсветится.</span></div>
  ${blocks}
  <h2>Вопросы жюри — 3 минуты</h2>
  <p class="sub">Отвечает тот, чья часть: одна-две фразы и цифра. Таблица законов и управление — на запасных слайдах, клавиша <kbd>9</kbd>.</p>
  ${qa}
  <h2>Как показывать</h2>
  <div class="box"><ul>
    <li>Файл <b>КРОХИ_презентация.html</b> — двойной щелчок, откроется в Edge или Chrome. Интернет не нужен: шрифты, кадры игры, видео Глюка и звуки внутри.</li>
    <li><kbd>F</kbd> — во весь экран. Дальше — <kbd>→</kbd>, пробел, кликер или клик по правой части. Назад — <kbd>←</kbd>.</li>
    <li>Звук ноутбука включить: смех Глюка, телепорт, «сгорел». <kbd>S</kbd> — выключить звук.</li>
    <li>С 1 на 2 слайд Глюк телепортируется: один клик и подождать 2 секунды.</li>
    <li>Репетиция: <kbd>N</kbd> — текст под слайдом, <kbd>T</kbd> — таймер, <kbd>R</kbd> — сброс. Если Глюк не двигается — нажмите <kbd>M</kbd>.</li>
    <li>Запасной вариант без анимации — <b>КРОХИ_презентация.pdf</b>.</li>
  </ul></div>
  <h2>До защиты</h2>
  <div class="box"><ul>${check}</ul></div>
</div>
<script>
(() => {
  const blk = [...document.querySelectorAll('.blk')], wt = document.getElementById('wt'), watch = document.getElementById('watch'), hint = document.getElementById('whint');
  let t0 = 0, iv = 0; const LIM = ${pitch.limitSec};
  const mmss = (s) => Math.floor(s / 60) + ':' + String(Math.floor(s % 60)).padStart(2, '0');
  const tick = () => { const s = (performance.now() - t0) / 1000; wt.textContent = mmss(s);
    const k = blk.findIndex((b) => s < +b.dataset.end); blk.forEach((b, i) => b.classList.toggle('now', i === (k < 0 ? blk.length - 1 : k)));
    watch.className = 'watch' + (s > LIM ? ' over' : ''); hint.textContent = s > LIM ? 'Время вышло — заканчиваем.' : 'По плану сейчас: блок ' + ((k < 0 ? blk.length - 1 : k) + 1); };
  document.getElementById('wgo').onclick = () => { if (iv) { clearInterval(iv); iv = 0; return; } t0 = performance.now(); iv = setInterval(tick, 250); tick(); };
  document.getElementById('wreset').onclick = () => { clearInterval(iv); iv = 0; wt.textContent = '0:00'; blk.forEach((b) => b.classList.remove('now')); };
})();
</script></body></html>
`;
writeFileSync(join(PITCH, 'КРОХИ_питч.html'), page);

// ── pitch.md: та же речь текстом (читается на GitHub и в любом редакторе)
const md = [`# «КРОХИ» — питч на 5 минут`, '',
  `Собрано из \`pitch/deck/pitch.json\` (\`node pitch/deck/build.mjs\`). Презентация — \`pitch/КРОХИ_презентация.html\` (офлайн, один файл), PDF — \`pitch/КРОХИ_презентация.pdf\`, страница репетиции — \`pitch/КРОХИ_питч.html\`.`, '',
  `${totalWords} слов · спокойно ${mmss(pitch.calmSec)} · бодро ${mmss(pitch.fastSec)} · лимит ${mmss(pitch.limitSec)}.`, '',
  hook ? `**Хук (${hook.who}, до первого слова):** ${hook.text}. ${hook.how}` : '', '',
  ...pitch.slides.flatMap((s, k) => [`## ${k + 1}. ${s.title} — ${P[s.who].name} (${mmss(s.start)}–${mmss(s.end)})`, '',
    ...s.parts.flatMap((p, i) => [`${i > 0 ? '*(клик)* ' : ''}${p}`, s.cues?.[i] ? `> на экране: ${s.cues[i]}` : '', '']).filter((x, i, a) => x !== '' || a[i - 1] !== ''),
    s.cut ? `**Если опаздываем:** ${s.cut}` : '', '']),
  '## Вопросы жюри', '', ...pitch.qa.flatMap((q) => [`**${q.q}** (${P[q.who].name})`, '', q.a, '']),
  '## До защиты', '', ...pitch.checklist.map((c) => `- ${c}`), ''].join('\n');
writeFileSync(join(PITCH, 'pitch.md'), md);
console.log('питч: КРОХИ_питч.html и pitch.md');

// ── PDF через Edge без интерфейса (все слайды подряд, ?all)
if (process.argv.includes('--pdf')) {
  const edge = ['C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Microsoft/Edge/Application/msedge.exe'].find(existsSync);
  if (!edge) throw new Error('не найден Edge');
  const pdf = join(PITCH, 'КРОХИ_презентация.pdf'), prof = join(HERE, 'out', 'edge-profile');
  mkdirSync(prof, { recursive: true });
  execFileSync(edge, ['--headless=new', '--disable-gpu', '--no-pdf-header-footer', `--user-data-dir=${prof}`, '--virtual-time-budget=8000',
    `--print-to-pdf=${pdf}`, `${pathToFileURL(DECK).href}?all`], { stdio: 'inherit', timeout: 180000 });
  console.log('PDF:', pdf);
}
