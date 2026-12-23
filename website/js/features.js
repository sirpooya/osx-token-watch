// The app windows on the features pages. The words in them are the app's own, in English.
// Sample figures only. They add up: every split of the seven days comes to $84.20.
// A page shows only the windows it has a place for
const $ = id => document.getElementById(id) || document.createElement('div')
const usd = v => '$' + v.toFixed(2), sum = a => a.reduce((s, v) => s + v, 0)
const CLAUDE = 'var(--claude)', CODEX = 'var(--codex)', INK = 'var(--ink)'
const bar = parts => `<div class="bar">${parts.map(([share, color]) => share > 0 ? `<i style="width:${share * 100}%;background:${color}"></i>` : '').join('')}</div>`
const items = (rows, format) => { const top = Math.max(...rows.map(r => r[1] + r[2])); return rows.map(([name, a, b, note]) => `<div class="item"><div class="row"><span>${name}${note ? ` <span class="s">&nbsp;${note}</span>` : ''}</span><span class="s">${format(a + b)}</span></div>${bar([[a / top, CLAUDE], [b / top, CODEX]])}</div>`).join('') }
const pairs = rows => rows.map(([a, b]) => `<div class="row" style="padding:3px 0"><span class="s">${a}</span><span>${b}</span></div>`).join('')
const tiles = list => `<div class="tiles">${list.map(([a, b]) => `<div class="tile"><b>${a}</b><span>${b}</span></div>`).join('')}</div>`
function tabs(id, names, show) {
  $(id).innerHTML = names.map(n => `<button type="button">${n}</button>`).join('')
  const buttons = [...$(id).children]
  const pick = i => { buttons.forEach((b, k) => b.setAttribute('aria-pressed', k === i)); show(names[i]) }
  buttons.forEach((b, i) => b.onclick = () => pick(i)); pick(0)
}

// Limits
{ const limits = { '5-Hour Limit': [46, 71, 84, 52, 23, 93, 61], 'Weekly All Models': [58, 66, 78, 9, 14, 31, 42] }, days = ['Thu', 'Fri', 'Sat', 'Sun', 'Mon', 'Tue', 'Wed']
  $('limits').innerHTML = '<div class="row" style="flex-wrap:wrap"><div id="limitTop"></div><div class="seg" id="limitTabs" style="margin:0"></div></div><div id="limitChart"></div>'
  tabs('limitTabs', Object.keys(limits), name => { const W = 464, H = 76, y = v => H - v / 100 * H, slot = (W - 34) / 7, values = limits[name], top = Math.max(...values)
    $('limitTop').innerHTML = `<span class="big" style="font-size:16px">${top}%</span> <span class="s">Highest · ${days[values.indexOf(top)]}</span>`
    $('limitChart').innerHTML = `<svg viewBox="0 -6 ${W} ${H + 24}" style="margin-top:8px">${[0, 50, 100].map(v => `<line x1="0" x2="${W - 34}" y1="${y(v)}" y2="${y(v)}" stroke="var(--line)"/>${v ? `<text x="${W}" y="${y(v) + 3}" text-anchor="end">${v}%</text>` : ''}`).join('')}${values.map((v, i) => { const x = i * slot + slot / 2
      return `<path d="M${x - 11} ${H}V${y(v) + 4}q0 -4 4 -4h14q4 0 4 4V${H}z" fill="${CLAUDE}"><title>${days[i]}: ${v}%</title></path><text x="${x}" y="${H + 15}" text-anchor="middle">${days[i]}</text>` }).join('')}</svg>` }) }

// Cost chart
{ const claude = [6.4, 9.8, 12.1, 7.3, 3.2, 8.9, 7.1], codex = [3.1, 4.6, 0, 6.2, 1.4, 8.3, 5.8], days = ['Thu', 'Fri', 'Sat', 'Sun', 'Mon', 'Tue', 'Wed']
  const scaled = (a, k) => a.map(v => v * k)
  const series = { 'By Provider': [['Claude', claude, CLAUDE], ['Codex', codex, CODEX]],
    'By Model': [['Opus 5.6', scaled(claude, .7), CLAUDE], ['Sonnet 5.6', scaled(claude, .3), 'var(--claude2)'], ['GPT-6.3 Astra', scaled(codex, .75), CODEX], ['GPT-6.2 Sol', scaled(codex, .25), 'var(--codex2)']] }
  tabs('split', Object.keys(series), name => { const W = 464, H = 100, y = v => H - v / 20 * H, slot = (W - 34) / 7
    $('chart').innerHTML = `<svg viewBox="0 -6 ${W} ${H + 24}" style="margin:8px 0 12px">${[0, 10, 20].map(v => `<line x1="0" x2="${W - 34}" y1="${y(v)}" y2="${y(v)}" stroke="var(--line)"/>${v ? `<text x="${W}" y="${y(v) + 3}" text-anchor="end">$${v}</text>` : ''}`).join('')}${days.map((day, i) => { let from = 0
      return series[name].map(([label, values, color]) => { const v = values[i]; if (!v) return ''; const top = y(from + v), height = y(from) - top - (from ? 1.5 : 0); from += v
        return `<rect x="${i * slot + slot / 2 - 11}" y="${top}" width="22" height="${Math.max(height, 1.5)}" rx="2" fill="${color}"><title>${day}, ${label}: ${usd(v)}</title></rect>` }).join('') + `<text x="${i * slot + slot / 2}" y="${H + 15}" text-anchor="middle">${day}</text>` }).join('')}</svg><div class="tiles">${series[name].map(([label, values, color]) => `<div><span class="s"><i class="dot" style="background:${color}"></i>${label}</span><br>${usd(sum(values))}</div>`).join('')}</div>` }) }

// Lists
const groups = {
  Project: [['shop-api', 26.9, 9.2], ['mobile-app', 12.4, 11.9], ['docs-site', 9.1, 4.1], ['design-tokens', 6.4, 4.2]],
  Branch: [['main', 28, 13.3, 'shop-api'], ['checkout', 14.6, 8, 'mobile-app'], ['fix-login', 7.4, 5, 'mobile-app'], ['redesign', 4.8, 3.1, 'docs-site']],
  Model: [['Opus 5.6', 38.36, 0], ['GPT-6.3 Astra', 0, 22.05], ['Sonnet 5.6', 16.44, 0], ['GPT-6.2 Sol', 0, 7.35]],
  Work: [['Coding', 18.4, 11], ['New Features', 12.2, 6], ['Testing', 9.1, 5], ['Research', 8.3, 4], ['Git', 6.8, 3.4]],
  Subagents: [['Explore', 6.2, 0], ['general-purpose', 3.85, 0], ['code-review', 1.9, 0]] }
tabs('groupTabs', Object.keys(groups), name => $('groups').innerHTML = items(groups[name], usd))
const counts = {
  Tools: [['Bash', 820, 610], ['Read', 540, 0], ['Edit', 310, 95], ['chrome-devtools', 122, 0, 'MCP']],
  Skills: [['code-review', 14, 0], ['release', 6, 0], ['dataviz', 3, 0]],
  Commands: [['git', 260, 150], ['pnpm', 180, 120], ['rg', 95, 140], ['curl', 40, 22]] }
tabs('countTabs', Object.keys(counts), name => $('counts').innerHTML = items(counts[name], v => v.toLocaleString('en-US') + '×'))

// Tokens
{ const parts = [['Cache read', 41.9, '190M', .7], ['Output', 18.3, '1.1M', .28], ['Cache write', 17.6, '3.9M', .45], ['Input', 6.4, '2.1M', .14]].sort((a, b) => b[3] - a[3])
  $('tokens').innerHTML = `<div class="bar" style="height:8px;border-radius:4px;margin:0 0 11px;background:none">${parts.map(p => `<i style="width:${p[1] / 84.2 * 100}%;background:${INK};opacity:${p[3]}"></i>`).join('')}</div><div class="tiles">${parts.map(p => `<div><span class="s"><i class="dot" style="background:${INK};opacity:${p[3]}"></i>${p[0]}</span><br>${usd(p[1])}<br><span class="s">${p[2]} tokens</span></div>`).join('')}</div>` }

// Flow
{ const models = [['Opus 5.6', CLAUDE, 1, .7], ['GPT-6.3 Astra', CODEX, 2, .75], ['Sonnet 5.6', CLAUDE, 1, .3], ['GPT-6.2 Sol', CODEX, 2, .25]], projects = groups.Project
  const W = 464, H = 170, gap = 14, scale = (H - gap * 3) / 84.2, L = 116, R = 336
  const cost = (m, p) => p[m[2]] * m[3], place = totals => { let y = 0; return totals.map(t => { const top = y; y += t * scale + gap; return top }) }
  const mt = models.map(m => sum(projects.map(p => cost(m, p)))), pt = projects.map(p => p[1] + p[2]), my = place(mt), py = place(pt), from = [...my], to = [...py]
  const ribbons = models.map((m, i) => projects.map((p, k) => { const h = cost(m, p) * scale, a = from[i], b = to[k], mid = (L + R) / 2; from[i] += h; to[k] += h
    return `<path d="M${L + 4} ${a}C${mid} ${a} ${mid} ${b} ${R} ${b}v${h}C${mid} ${b + h} ${mid} ${a + h} ${L + 4} ${a + h}z" fill="${m[1]}" opacity=".3"><title>${m[0]} → ${p[0]}: ${usd(cost(m, p))}</title></path>` }).join('')).join('')
  const label = (x, y, name, v, anchor) => `<text class="n" x="${x}" y="${y - 1}" text-anchor="${anchor}">${name}</text><text x="${x}" y="${y + 11}" text-anchor="${anchor}">${usd(v)}</text>`
  $('flow').innerHTML = `<svg viewBox="0 -6 ${W} ${H + 14}">${ribbons}${models.map((m, i) => `<rect x="${L}" y="${my[i]}" width="4" height="${mt[i] * scale}" rx="2" fill="${m[1]}"/>` + label(L - 8, my[i] + mt[i] * scale / 2, m[0], mt[i], 'end')).join('')}${projects.map((p, k) => `<rect x="${R}" y="${py[k]}" width="4" height="${pt[k] * scale}" rx="2" fill="var(--gray)"/>` + label(R + 12, py[k] + pt[k] * scale / 2, p[0], pt[k], 'start')).join('')}</svg>` }

// Changes
{ const rows = [['shop-api', 9.4], ['Sonnet 5.6', 5.1], ['mobile-app', 4.8], ['docs-site', -2.6], ['GPT-6.2 Sol', -1.9]]
  $('changes').innerHTML = rows.map(([name, v]) => { const w = Math.max(2, 56 * Math.abs(v) / 9.4)
    return `<div class="row" style="padding:4px 0"><span style="flex:1">${name}</span><svg viewBox="0 0 120 13" style="width:120px;height:13px"><rect x="59.5" width="1" height="13" fill="var(--line)"/><rect x="${v > 0 ? 62 : 58 - w}" y="4" width="${w}" height="5" rx="2.5" fill="${INK}" opacity="${v > 0 ? .55 : .22}"/></svg><span class="s" style="width:56px;text-align:right">${v > 0 ? '+' : '−'}${usd(Math.abs(v))}</span></div>` }).join('') }

// Heatmaps
const shade = v => v ? ` style="background:rgba(var(--green),${[0, .28, .48, .7, .95][v]})"` : ''
{ const days = ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri'], level = (d, h) => h < 8 || h > 22 ? 0 : Math.max(0, Math.min(4, Math.round(2.2 + 1.8 * Math.sin((h - 6) / 3.1 + d) - (d === 6 ? 1.6 : 0))))
  $('hours').innerHTML = `<div style="margin-bottom:10px"><span class="big" style="font-size:16px">$3.10</span> <span class="s">Tue 3 PM</span></div><div class="heat" style="grid-template-columns:30px repeat(24,1fr)">${days.map((d, k) => `<span class="s" style="font-size:10px">${d}</span>` + Array.from({ length: 24 }, (_, h) => `<i${shade(level(k, h))}></i>`).join('')).join('')}<span></span>${['12 AM', '6 AM', '12 PM', '6 PM'].map(t => `<span class="s" style="font-size:10px;grid-column:span 6">${t}</span>`).join('')}</div>` }
{ const weeks = 28, level = i => { const w = Math.floor(i / 7), n = (i * 7919 + 13) % 17; return n < 13 - w * .4 ? 0 : 1 + (n + w) % 4 }
  $('year').innerHTML = `<div style="margin-bottom:10px"><span class="big" style="font-size:16px">2.4B</span> <span class="s">tokens in the last year</span></div><div class="heat" style="grid-template-rows:repeat(7,13px);grid-auto-flow:column;grid-auto-columns:1fr">${Array.from({ length: weeks * 7 }, (_, i) => `<i${shade(level(i))}></i>`).join('')}</div><div class="row s" style="margin-top:10px"><span>${Array.from({ length: weeks * 7 }, (_, i) => level(i)).filter(Boolean).length} active days</span><span>Less ${[0, 1, 2, 3, 4].map(v => `<i class="dot" style="border-radius:2px;margin:0 1px;background:${v ? `rgba(var(--green),${[0, .28, .48, .7, .95][v]})` : 'var(--track)'}"></i>`).join('')} More</span></div>` }

// Share card. The three switches do what they do in the app.
{ const shares = [['Opus 5.6', 48], ['GPT-6.3 Astra', 24], ['Sonnet 5.6', 20], ['GPT-6.2 Sol', 8]], level = i => { const w = Math.floor(i / 7), n = (i * 7919 + 13) % 17; return i === 258 || (i < 258 && n < 15 - w * .32) ? 0 : 1 + (n + w) % 4 }
  $('share').innerHTML = `<div class="shot"><div class="row"><span class="row" style="gap:7px"><img src="images/icon.png" alt="" width="22" height="22"><b>TokenWatch</b></span><span class="s">7 Days</span></div><div class="row" style="align-items:flex-end;margin-top:12px"><div><strong>197M</strong><span class="s">tokens<span class="cost"> · $84.20 at API prices</span></span></div><div class="models">${shares.map(([name, v]) => `<div class="row"><span>${name}</span><span class="s">${v}%</span></div>`).join('')}</div></div><div class="heat">${Array.from({ length: 39 * 7 - 2 }, (_, i) => `<i${shade(level(i))}></i>`).join('')}</div><div class="s" style="display:flex;gap:14px;flex-wrap:wrap">${['38 sessions', '412 prompts', '12 day streak'].map(t => `<span>${t}</span>`).join('')}</div></div>` +
    `<div class="switches">${[['Models', 'models', true], ['Cost', 'cost'], ['Dark', 'dark']].map(([name, key, on]) => `<label>${name}<input type="checkbox" role="switch" data-key="${key}"${on ? ' checked' : ''}></label>`).join('')}</div><div class="row"><span class="btn">Close</span><span style="margin-left:auto" class="btn">Save…</span><span class="btn">Copy Image</span></div>`
  const shot = $('share').querySelector('.shot')
  if (shot) { const set = input => shot.classList.toggle(input.dataset.key, input.checked)
    $('share').querySelectorAll('input').forEach(input => { set(input); input.onchange = () => set(input) }) } }

// Session
{ const values = [2, 3, 5, 0, 4, 9, 6, 0, 0, 0, 7, 5, 8, 3, 0, 0, 4, 10, 6, 2], other = (name, sub, cost, color) => `<hr><div class="row"><span><i class="dot" style="background:${color}"></i>${name}<br><span class="s" style="margin-left:13px">${sub}</span></span><span class="s">${cost} ›</span></div>`
  $('session').innerHTML = `<div class="row"><span><i class="dot" style="background:${CLAUDE}"></i>Checkout rewrite<br><span class="s" style="margin-left:13px">shop-api · Dec 19</span></span><span class="s">$14.80 ⌄</span></div><div style="padding:12px 0 0 13px">${tiles([['46', 'Prompts'], ['612', 'Replies'], ['5h 20m', 'Duration'], ['9×', 'vs. Usual']])}<svg viewBox="0 0 440 44" style="margin-top:12px">${values.map((v, i) => `<rect x="${i * 22}" y="${43 - v * 4.2}" width="16" height="${Math.max(v * 4.2, 1)}" rx="1.5" fill="${v ? CLAUDE : 'var(--line)'}"/>`).join('')}</svg><p style="margin:12px 0">$10.36 (70%) went on reading the conversation again with every reply. A new session starts from zero.</p><hr><div class="s" style="margin-bottom:4px">Most Expensive Prompts</div>${pairs([['31 &nbsp;<span style="color:var(--ink)">Move the cart to the new API</span>', '$1.92'], ['12 &nbsp;<span style="color:var(--ink)">Fix the failing payment tests</span>', '$1.35'], ['44 &nbsp;<span style="color:var(--ink)">Review everything once more</span>', '$1.10']])}<hr>${pairs([['Opus 5.6', '$14.80'], ['Of which subagents', '$2.15'], ['Work', 'Coding, Testing']])}</div>` + other('Login screen', 'mobile-app · Dec 21', '$8.30', CODEX) + other('Search on the docs page', 'docs-site · Dec 18', '$5.45', CLAUDE) }

// Results
$('work').innerHTML = `<div class="row" style="gap:36px"><span style="font-size:32px;font-weight:600;line-height:34px;padding-left:2px">A</span><div style="flex:1">${tiles([['89%', 'Right First Time'], ['97%', 'From Cache'], ['$2.10', 'Redone']])}</div></div><hr>${tiles([['$0.20', 'Per Prompt'], ['$3.66', 'Per Commit'], ['6m', 'To First Edit']])}<hr><div class="s" style="margin-bottom:4px">Most Edited Files</div>${[['cart.ts', '14 edits · 5 sessions'], ['LoginView.swift', '9 edits · 3 sessions'], ['README.md', '6 edits · 3 sessions']].map(([a, b]) => `<div class="row" style="padding:3px 0"><span>${a}</span><span class="s">${b}</span></div>`).join('')}`
$('ended').innerHTML = items([['On the Main Branch', 27.6, 14.2, '16 sessions'], ['On Another Branch', 9.4, 6.1, '6 sessions'], ['Not Committed', 6.3, 3.9, '5 sessions'], ['Reverted', 1.8, 0, '1 session'], ['Nothing Edited', 9.7, 5.2, '10 sessions']], usd)

// Waste
{ const card = (title, saved, detail, body, button) => `<div class="card"><div class="row"><span style="font-weight:500">${title}</span><span class="s">about ${saved} tokens</span></div><div class="s" style="font-size:11px;margin:3px 0 11px">${detail}</div>${body}${button ? `<div class="row" style="margin-top:9px;justify-content:flex-end"><span class="btn">${button}</span></div>` : ''}</div>`
  $('waste').innerHTML = card('Very Long Conversations', '12M', 'Replies that read more than 200K tokens again. Use /clear for a new task, or /compact.', items([['Checkout rewrite', 148, 0], ['Login screen', 0, 61]], v => v + '×')) +
    card('Long CLAUDE.md', '900K', 'Loaded into every session of the project.', items([['shop-api/CLAUDE.md', 18, 0]], v => v + 'K tokens'), 'Copy Prompt') +
    card('Unused Skills', '210K', 'Listed in every session, never used.', ['pdf-forms', 'old-release', 'slides', 'icon-maker'].map(n => `<span class="chip">${n}</span>`).join(''), 'Copy Command') }

// The dashboard on the homepages: one button per page of the app's Insights tab
document.querySelectorAll('.dashboard').forEach(box => {
  const buttons = [...box.querySelectorAll('.tabs button')], pages = [...box.querySelectorAll('.stage > *')]
  const show = i => {
    buttons.forEach((b, k) => b.setAttribute('aria-pressed', k === i))
    pages.forEach((p, k) => p.classList.toggle('off', k !== i))
    box.querySelector('.note').textContent = buttons[i].dataset.note
  }
  buttons.forEach((b, i) => b.addEventListener('click', () => show(i)))
  show(0)
})
