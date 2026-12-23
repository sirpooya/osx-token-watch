// The app's panel and menu bar rings, drawn with HTML and SVG instead of screenshots.
//   <div data-panel="both"></div>            the panel (both | all)
//   <span data-rings="both"></span>          the menu bar rings (both | all, or one limit)
//   the same with "status"                   a service that is down, in the menu bar and in the panel
//   the same with "tools"                    Cursor, Gemini and GitHub Copilot, without Claude and Codex
//   <div data-panel="detailed"></div>        the panel with the Detailed list style
//   <div data-usage></div>                   the panel's Usage tab, with working menus
//   <div data-live></div>                    the panel's Sessions tab
//   <div data-widgets></div>                 the desktop widgets, seven of the eight, light (or just two with "few")
//   <div data-appearance></div>              buttons for light and dark over a stage, see .stage.dark in site.css
//   <div data-gallery></div>                 the Mac's widget gallery with all eight, dark, to scroll through
//   <div data-try></div>                     a menu bar and panel to click through
//   <div class="showcase">                 buttons that switch the menu bar preview, see VIEWS
// Sizes and colors are the app's own (UsageLimitBarRow, ShapeIconRenderer). Sample figures only.
(() => {
  const LIMITS = {
    five:     { shape: 'circle',  color: '#34C759', used: 42, passed: .57 },
    weekly:   { shape: 'week',    color: '#C084FC', used: 78, passed: .56 },
    extra:    { shape: 'hexagon', color: '#FF9ECD', used: 35, passed: 0 },
    opus:     { shape: 'square',  color: '#FBBF24', used: 61, passed: .56 },
    sonnet:   { shape: 'cut',     color: '#64C8FF', used: 24, passed: .56 },
    xFive:    { shape: 'circle',  color: '#2DD4BF', used: 56, passed: .37 },
    xWeekly:  { shape: 'week',    color: '#60A5FA', used: 31, passed: .26 },
    xExtra:   { shape: 'hexagon', color: '#F59E0B', used: 35, passed: 0 },
    // The other tools' limits are all circles, each tool in two tones of its own color (ToolLimitDisplay)
    cursorPlan:  { shape: 'circle', color: '#64748B', used: 64, passed: .6 },
    cursorExtra: { shape: 'circle', color: '#94A3B8', used: 18, passed: .6 },
    geminiPro:   { shape: 'circle', color: '#4285F4', used: 81, passed: .62 },
    geminiFlash: { shape: 'circle', color: '#7FB2FF', used: 27, passed: .62 },
    copilot:     { shape: 'circle', color: '#8957E5', used: 46, passed: .73 },
    // The second accounts in the large widget
    five2:    { shape: 'circle',  color: '#34C759', used: 12, passed: .3 },
    weekly2:  { shape: 'week',    color: '#C084FC', used: 45, passed: .5 },
    xFive2:   { shape: 'circle',  color: '#2DD4BF', used: 8,  passed: .2 },
    xWeekly2: { shape: 'week',    color: '#60A5FA', used: 64, passed: .7 }
  };
  const SETS = {
    both: [['five', 'weekly', 'opus'], ['xFive', 'xWeekly']],
    all:  [['five', 'weekly', 'extra', 'opus', 'sonnet'], ['xFive', 'xWeekly', 'xExtra']],
    tools: [['cursorPlan', 'cursorExtra'], ['geminiPro', 'geminiFlash'], ['copilot']]
  };
  SETS.status = SETS.both;
  // Same words as the app in each language. The app has no Persian, so that page shows the English panel.
  const WORDS = {
    en: { five: '5-Hour Limit', weekly: 'Weekly All Models', extra: 'Extra Usage', model: 'Weekly ', hours: n => `${n}h left`, days: n => `${n}d left`, included: 'Included Usage', daily: n => `Daily ${n}`, premium: 'Premium Requests', money: '$32.50 remaining', credits: '650 credits remaining',
      today: t => `Today ${t} ${t < '12' ? 'AM' : 'PM'}`, date: (d, h) => `Dec ${d} ${h % 12 || 12} PM`, day: 'Wed', down: 'Claude Code is down', since: 'since 9:12 AM', tabs: ['Limits', 'Usage', 'Sessions'], all: 'All', yesterday: 'Yesterday', month: '30 Days', amount: n => `${n} tokens`, prices: 'What this would cost at API prices. Your plan is not billed this way.', cache: 'Cache', warm: t => `Warm until ${t} AM`, cold: n => `Cold, reads ${n} again`, cached: n => `${n} from cache`, states: ['Needs You', 'Working', 'Idle'], ago: ['1m', '4m', '18m', '1h'], week: 'Weekly', now: 'Today', tokens: '31M tokens', sessions: '6 sessions', activity: 'Token Activity', streak: '12 in a row', display: 'Display', theme: 'Theme', themes: ['Mono', 'Colorful', 'Usage'], left: 'Show Remaining', marker: 'Show Time Marker', list: 'List Style', lists: ['Standard', 'Compact', 'Detailed'], usedOf: n => `${n}% used`, leftOf: n => `${n}% left`, resets: t => `Resets in ${t}`, atReset: n => `~${n}% left at reset`, spare: n => `~${n}% spare`, limitIn: t => `Limit in ${t}`, refresh: 'Refresh', settings: 'Settings' },
    ja: { five: '5時間制限', weekly: '週間全モデル', extra: '追加使用量', model: '週間', hours: n => `残り${n}時間`, days: n => `残り${n}日`, included: 'プラン内の使用量', daily: n => `1日の${n}`, premium: 'プレミアムリクエスト', money: '残り$32.50', credits: '残り 650 クレジット',
      today: t => `今日 ${t}`, date: (d, h) => `12月${d}日 ${h}時`, day: '水', down: 'Claude Code が停止中', since: '09:12 から', tabs: ['制限', '使用量', 'セッション'], all: 'すべて', yesterday: '昨日', month: '30日間', amount: n => `${n} トークン`, prices: 'API 料金で計算した場合の金額です。プランの請求額ではありません。', cache: 'キャッシュ', warm: t => `${t}まで有効`, cold: n => `期限切れ、${n}を再読込`, cached: n => `キャッシュ利用 ${n}`, states: ['確認待ち', '作業中', '待機中'], ago: ['1分', '4分', '18分', '1時間'], week: '週間', now: '今日', tokens: '31M トークン', sessions: '6セッション', activity: 'トークンの利用状況', streak: '連続12日', display: '表示', theme: 'テーマ', themes: ['モノクロ', 'カラフル', '使用量'], left: '残量を表示', marker: 'タイムマーカーを表示', list: 'リストのスタイル', lists: ['標準', 'コンパクト', '詳細'], usedOf: n => `${n}% 使用済み`, leftOf: n => `残り${n}%`, resets: t => `${t}後にリセット`, atReset: n => `リセット時に約${n}%残る見込み`, spare: n => `余裕は約${n}%`, limitIn: t => `${t}後に上限`, refresh: '更新', settings: '設定' },
    ko: { five: '5시간 제한', weekly: '주간 전체 모델', extra: '추가 사용량', model: '주간 ', hours: n => `${n}시간 남음`, days: n => `${n}일 남음`, included: '포함된 사용량', daily: n => `일일 ${n}`, premium: '프리미엄 요청', money: '$32.50 더 사용 가능', credits: '650 크레딧 남음',
      today: t => `오늘 ${t}`, date: (d, h) => `12월${d}일 ${h}시`, day: '수', down: 'Claude Code 중단됨', since: '09:12부터', tabs: ['한도', '사용량', '세션'], all: '전체', yesterday: '어제', month: '30일', amount: n => `${n} 토큰`, prices: 'API 요금으로 계산한 금액입니다. 요금제는 이렇게 청구되지 않습니다.', cache: '캐시', warm: t => `${t}까지 유효`, cold: n => `만료됨, ${n} 다시 읽음`, cached: n => `캐시 사용 ${n}`, states: ['확인 필요', '작업 중', '대기 중'], ago: ['1분', '4분', '18분', '1시간'], week: '주간', now: '오늘', tokens: '31M 토큰', sessions: '세션 6개', activity: '토큰 활동', streak: '연속 12일', display: '표시', theme: '테마', themes: ['단색', '컬러', '사용량'], left: '남은 용량 표시', marker: '시간 마커 표시', list: '목록 스타일', lists: ['표준', '간단히', '자세히'], usedOf: n => `${n}% 사용`, leftOf: n => `${n}% 남음`, resets: t => `${t} 후 재설정`, atReset: n => `재설정 시 약 ${n}% 남음`, spare: n => `여유 약 ${n}%`, limitIn: t => `${t} 후 한도 도달`, refresh: '새로 고침', settings: '설정' },
    'zh-CN': { finder: '访达', five: '5小时限制', weekly: '每周全部模型', extra: '额外用量', model: '每周', hours: n => `还剩 ${n}小时`, days: n => `还剩 ${n}天`, included: '套餐内用量', daily: n => `每日 ${n}`, premium: '高级请求', money: '还可使用 $32.50', credits: '还剩 650 点',
      today: t => `今天 ${t}`, date: (d, h) => `12月${d}日 ${h}时`, day: '周三', down: 'Claude Code 无法使用', since: '09:12 起', tabs: ['限额', '用量', '会话'], all: '全部', yesterday: '昨天', month: '30 天', amount: n => `${n} 个 token`, prices: '按 API 价格计算的费用，你的订阅并非这样计费。', cache: '缓存', warm: t => `有效至 ${t}`, cold: n => `已过期，需重读 ${n}`, cached: n => `${n} 来自缓存`, states: ['等待确认', '运行中', '空闲'], ago: ['1分钟', '4分钟', '18分钟', '1小时'], week: '每周', now: '今天', tokens: '31M 个 token', sessions: '6 个会话', activity: 'Token 活动', streak: '连续 12 天', display: '显示', theme: '主题', themes: ['单色', '多彩', '用量'], left: '显示剩余', marker: '显示时间标记', list: '列表样式', lists: ['标准', '紧凑', '详细'], usedOf: n => `已用 ${n}%`, leftOf: n => `剩余 ${n}%`, resets: t => `${t}后重置`, atReset: n => `重置时约剩 ${n}%`, spare: n => `约余 ${n}%`, limitIn: t => `${t}后达到上限`, refresh: '刷新', settings: '设置' },
    'zh-TW': { five: '5小時限制', weekly: '每週全部模型', extra: '額外用量', model: '每週', hours: n => `還剩 ${n}小時`, days: n => `還剩 ${n}天`, included: '方案內用量', daily: n => `每日 ${n}`, premium: '進階請求', money: '還可使用 $32.50', credits: '還剩 650 點',
      today: t => `今天 ${t}`, date: (d, h) => `12月${d}日 ${h}時`, day: '週三', down: 'Claude Code 無法使用', since: '09:12 起', tabs: ['限額', '用量', '工作階段'], all: '全部', yesterday: '昨天', month: '30 天', amount: n => `${n} 個 token`, prices: '依 API 價格計算的費用，你的訂閱並非這樣計費。', cache: '快取', warm: t => `有效至 ${t}`, cold: n => `已過期，需重讀 ${n}`, cached: n => `${n} 來自快取`, states: ['等待確認', '執行中', '閒置'], ago: ['1分鐘', '4分鐘', '18分鐘', '1小時'], week: '每週', now: '今天', tokens: '31M 個 token', sessions: '6 個工作階段', activity: 'Token 活動', streak: '連續 12 天', display: '顯示', theme: '主題', themes: ['單色', '多彩', '用量'], left: '顯示剩餘', marker: '顯示時間標記', list: '列表樣式', lists: ['標準', '緊湊', '詳細'], usedOf: n => `已用 ${n}%`, leftOf: n => `剩餘 ${n}%`, resets: t => `${t}後重置`, atReset: n => `重置時約剩 ${n}%`, spare: n => `約餘 ${n}%`, limitIn: t => `${t}後達到上限`, refresh: '重新整理', settings: '設定' }
  };
  const w = WORDS[document.documentElement.lang] || WORDS.en;
  const TEXT = {
    five: [w.five, w.hours(2)], weekly: [w.weekly, w.days(3)], extra: [w.extra, w.money],
    opus: [w.model + 'Opus', w.days(3)], sonnet: [w.model + 'Sonnet', w.days(3)],
    xFive: [w.five, w.hours(3)], xWeekly: [w.weekly, w.days(5)], xExtra: [w.extra, w.credits],
    cursorPlan: [w.included, w.days(12)], cursorExtra: [w.extra, w.days(12)], geminiPro: [w.daily('Pro'), w.hours(9)],
    geminiFlash: [w.daily('Flash'), w.hours(9)], copilot: [w.premium, w.days(8)]
  };

  // For a sample Wednesday, December 23, 9:41: when each limit starts again, its name and time in the compact list
  const RESETS = {
    five: [w.today('11:50'), '5h', '2h 9m'], weekly: [w.date(26, 12), '7d', '3d 2h'], opus: [w.date(26, 12), 'Opus', '3d 2h'],
    xFive: [w.today('12:50'), '5h', '3h 9m'], xWeekly: [w.date(28, 15), '7d', '5d 5h']
  };

  // Outlines in the app's 18pt icon, clockwise from 12 o'clock, with their length
  const CIRCLE = 'M9 2a7 7 0 1 1 0 14a7 7 0 1 1 0-14';
  const OUTLINES = {
    circle: [CIRCLE, 43.98],
    week: [CIRCLE, 43.98],
    hexagon: ['M9 2.07H13L17 9L13 15.93H5L1 9L5 2.07Z', 48],
    square: ['M9 2H13a3 3 0 0 1 3 3V13a3 3 0 0 1-3 3H5a3 3 0 0 1-3-3V5a3 3 0 0 1 3-3Z', 50.85],
    cut: ['M9 2H12.5L16 5.5V13a3 3 0 0 1-3 3H5a3 3 0 0 1-3-3V5a3 3 0 0 1 3-3Z', 50.09]
  };
  // How the menu bar can look. Each one is a setting of the app.
  const VIEWS = { mono: { mono: true }, usage: { ramp: true }, numbers: { text: 'inline' }, stacked: { text: 'stacked' }, bars: { text: 'bars' }, remaining: { left: true }, marker: { marker: true } };
  const shown = (name, view) => view.left ? 100 - LIMITS[name].used : LIMITS[name].used;
  // Usage theme: the app's blue, amber and red (UsagePaceStatus)
  const colorOf = (name, view) => {
    const { color, used } = LIMITS[name];
    return view.mono ? 'currentColor' : view.ramp ? (used < 70 ? '#007AFF' : used < 90 ? '#F3B63F' : '#C54A41') : color;
  };
  const ring = (name, view) => {
    const { shape, used, passed } = LIMITS[name], [path, length] = OUTLINES[shape], value = shown(name, view);
    // The round cap adds to the stroke, so the app takes its width off again
    const sweep = length * value / 100 - 2.5 * Math.min(1, value / 50);
    // A weekly limit's track is cut into seven days
    const days = shape === 'week' ? ` stroke-dasharray="${length / 7 - 1.5} 1.5" stroke-dashoffset="-.75"` : '';
    const strength = view.mono ? (used <= 50 ? .8 : used <= 75 ? .9 : 1) : 1;
    // The time marker is a short piece of a wide outline: first a gap in the bar's color, then the mark in it
    const mark = (size, color) => `<path d="${path}" stroke="${color}" stroke-width="3.4" stroke-dasharray="${size} ${length}" stroke-dashoffset="${size / 2 - length * (view.left ? 1 - passed : passed)}"/>`;
    return `<svg viewBox="0 0 18 18" fill="none" stroke-linejoin="round"><path d="${path}" stroke="currentColor" stroke-opacity=".28" stroke-width="1.5"${days}/>` +
      `<path d="${path}" stroke="${colorOf(name, view)}" stroke-opacity="${strength}" stroke-width="2.5" stroke-linecap="round" stroke-dasharray="${sweep} ${length}" stroke-dashoffset="-1.25"/>` +
      (view.marker ? mark(2.6, 'var(--bar)') + mark(1, 'currentColor') : '') +
      `<text x="9" y="11.6" text-anchor="middle" fill="currentColor">${value}</text></svg>`;
  };
  // The service status mark, before a service's rings: it is about the service and not about one limit
  const WARNING = '<svg viewBox="0 0 18 18" fill="none" stroke="#FF3B30" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M9 3.6 15 14H3Z"/><path d="M9 7.6v2.6M9 12.1v.01"/></svg>';
  const figure = (name, view) => `<b style="color:${colorOf(name, view)}">${shown(name, view)}%</b>`;
  // The first three limits as small bars on top of each other
  const bars = (names, view) => {
    const three = names.slice(0, 3), top = 11 - 3 * three.length;
    return `<svg class="bars" viewBox="0 0 24 18">${three.map((name, i) => {
      const box = `y="${top - 1 + i * 6}" height="4" rx="2"`;
      return `<rect ${box} width="24" fill="currentColor" opacity=".25"/><rect ${box} width="${.24 * shown(name, view)}" fill="${colorOf(name, view)}"/>`;
    }).join('')}</svg>`;
  };
  const group = (names, view) => {
    if (!view.text) return names.map(name => ring(name, view)).join('');
    if (view.text === 'bars') return bars(names, view);
    const figures = names.map(name => figure(name, view));
    if (view.text === 'inline') return figures.join('');
    // Two on top of each other, or three in smaller text
    const rows = figures.length === 3 || figures.length > 4 ? 3 : 2;
    return figures.map((f, i) => i % rows ? '' : `<span${rows === 3 ? ' class="three"' : ''}>${figures.slice(i, i + rows).join('')}</span>`).join('');
  };
  const drawRings = (el, view = {}) => {
    const name = el.dataset.rings;
    el.classList.add('mock-rings');
    el.innerHTML = (LIMITS[name] ? [[name]] : SETS[name]).map((names, i) => (name === 'status' && i === 0 ? WARNING : '') + group(names, view)).join('<i></i>');
  };
  document.querySelectorAll('[data-rings]').forEach(el => drawRings(el));

  // The menu bar preview: one button per view, on a light and on a dark menu bar
  document.querySelectorAll('.showcase:not(.dashboard)').forEach(box => {
    const buttons = [...box.querySelectorAll('button')], limits = box.querySelector('ul');
    const bars = document.createElement('div');
    bars.className = 'mock-bars';
    bars.innerHTML = '<div><strong>FINDER</strong><span data-rings="both"></span><span>9:41</span></div>'.replace('FINDER', w.finder || 'Finder').repeat(2);
    limits.after(bars);
    const show = button => {
      const view = VIEWS[button.dataset.view];
      buttons.forEach(b => b.setAttribute('aria-pressed', b === button));
      limits.hidden = !!view;
      bars.hidden = !view;
      if (view) bars.querySelectorAll('[data-rings]').forEach(el => drawRings(el, view));
      box.querySelector('.note').textContent = button.dataset.note;
    };
    buttons.forEach(b => b.addEventListener('click', () => show(b)));
    show(buttons[0]);
  });

  const REFRESH = '<svg class="mock-refresh" viewBox="0 0 24 24" fill="none"><path d="M16.924 16.023C15.647 17.872 13.507 19.084 11.084 19.084 7.174 19.084 4 15.918 4 12 4 8.091 7.174 4.916 11.084 4.916 14.937 4.916 18.07 7.986 18.175 11.814" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/><path d="M20 8.096L18.392 11.9 14.609 10.3" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  const GEAR = '<svg class="" viewBox="0 0 24 24" fill="none"><path d="M5.517 5.81C5.568 5.686 5.666 5.588 5.789 5.537L7.27 4.92C7.394 4.869 7.532 4.869 7.656 4.92L8.88 5.427C9.137 5.534 9.431 5.411 9.537 5.154L10.04 3.928C10.091 3.804 10.188 3.706 10.312 3.655L11.793 3.039C11.916 2.987 12.055 2.987 12.179 3.038L13.661 3.654C13.784 3.705 13.881 3.803 13.932 3.925L14.441 5.148C14.548 5.404 14.842 5.525 15.098 5.419L16.321 4.91C16.443 4.859 16.581 4.859 16.704 4.909L18.19 5.517C18.314 5.568 18.412 5.666 18.464 5.789L19.08 7.27C19.131 7.394 19.131 7.532 19.08 7.656L18.573 8.88C18.466 9.137 18.589 9.431 18.846 9.537L20.072 10.04C20.196 10.091 20.294 10.188 20.345 10.312L20.962 11.793C21.013 11.916 21.013 12.055 20.962 12.179L20.346 13.661C20.295 13.784 20.197 13.881 20.075 13.932L18.852 14.441C18.596 14.548 18.475 14.842 18.581 15.098L19.09 16.321C19.141 16.443 19.141 16.581 19.091 16.704L18.483 18.19C18.432 18.314 18.334 18.412 18.211 18.464L16.73 19.08C16.606 19.131 16.468 19.131 16.344 19.08L15.12 18.573C14.863 18.466 14.569 18.589 14.463 18.846L13.96 20.072C13.91 20.196 13.812 20.294 13.688 20.345L12.207 20.962C12.084 21.013 11.945 21.013 11.822 20.962L10.339 20.346C10.216 20.295 10.119 20.197 10.068 20.075L9.559 18.852C9.452 18.596 9.158 18.475 8.902 18.581L7.679 19.09C7.557 19.141 7.419 19.141 7.296 19.091L5.81 18.483C5.686 18.432 5.588 18.334 5.537 18.211L4.92 16.73C4.869 16.606 4.869 16.468 4.92 16.344L5.427 15.12C5.534 14.863 5.411 14.569 5.154 14.463L3.928 13.96C3.804 13.91 3.706 13.812 3.655 13.688L3.039 12.207C2.987 12.084 2.987 11.945 3.038 11.822L3.654 10.339C3.705 10.216 3.803 10.119 3.925 10.068L5.148 9.559C5.404 9.452 5.525 9.158 5.419 8.902L4.91 7.679C4.859 7.557 4.859 7.419 4.909 7.296L5.517 5.81Z" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/><path d="M10.923 9.4C12.34 8.813 14.015 9.507 14.601 10.923 15.188 12.34 14.494 14.015 13.078 14.602 11.661 15.188 9.986 14.495 9.399 13.078 8.813 11.661 9.506 9.986 10.923 9.4Z" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  const barOf = (name, view) => {
    const { used, passed } = LIMITS[name], value = shown(name, view), at = (view.left ? 1 - passed : passed) * 100;
    const track = view.ramp ? `;background:${used < 70 ? '#C7DDF8' : used < 90 ? '#F6DDAA' : '#F6D8D7'}` : '';
    // On a Mono fill the marker is cut out, a dark one could not be seen
    const cut = view.list === 2 ? ';box-shadow:1.5px 0 #f2f2f2,-1.5px 0 #f2f2f2' : ';background:#fff';
    const mark = view.marker ? `<u style="left:${at}%${view.mono && at < value ? cut : ''}"></u>` : '';
    return `<div class="mock-bar" style="${track.slice(1)}"><i style="width:${value}%;background:${view.mono ? 'rgba(0,0,0,.75)' : colorOf(name, view)}"></i>${mark}</div>`;
  };
  // Where a limit ends up at the pace so far, in the detailed list (UsageOutlook)
  const outlook = name => {
    const { used, passed } = LIMITS[name], left = Math.floor(100 - used / passed);
    if (left > 0) return left < 10 ? w.spare(left) : w.atReset(left);
    const minutes = (name.endsWith('ive') ? 5 : 168) * 60 * passed * (100 - used) / used, hours = Math.floor(minutes / 60);
    return w.limitIn(hours >= 24 ? `${Math.floor(hours / 24)}d` : hours >= 2 ? `${hours}h` : `${hours ? hours + 'h ' : ''}${Math.floor(minutes % 60)}m`);
  };
  // view.list: 0 standard, 1 compact, 2 detailed
  const row = (name, view = {}) => {
    const value = `<span>${shown(name, view)}%</span>`, time = view.dates ? RESETS[name][0] : TEXT[name][1];
    if (view.list === 2) return `<div class="mock-detail"><p><b>${TEXT[name][0]}</b><span>${outlook(name)}</span></p>${barOf(name, { ...view, marker: true })}` +
      `<p><span>${(view.left ? w.leftOf : w.usedOf)(shown(name, view))}</span><span>${view.dates ? time : w.resets(RESETS[name][2].split(' ')[0])}</span></p></div>`;
    if (view.list === 1) return `<div class="mock-line"><span>${RESETS[name][1]}</span>${barOf(name, view)}<b>${shown(name, view)}%</b><span>${view.dates ? time : RESETS[name][2]}</span></div>`;
    return `<div class="mock-row"><p><b>${TEXT[name][0]}</b><span> · ${time}</span></p>${value}${barOf(name, view)}</div>`;
  };
  const MARKS = { Cursor: 'providers/cursor', Gemini: 'providers/gemini', 'GitHub Copilot': 'providers/copilot' };
  const section = (names, brand, plan, buttons = '', view) =>
    `<div class="mock-head"><img src="images/${MARKS[brand] || brand.toLowerCase() + '-mark'}.svg" alt=""><b>${brand}</b><span>${plan}</span>${buttons}</div>` +
    `<div class="mock-list">${names.map(name => row(name, view)).join('')}</div>`;
  // Claude over Codex. The detailed list has a card for each instead of the line between them.
  const services = (claude, codex, view) => {
    const both = [section(claude, 'Claude', 'Max 5x', '', view), section(codex, 'Codex', 'Plus', '', view)];
    return view.list === 2 ? both.map(html => `<div class="mock-card">${html}</div>`).join('') : both.join('<hr>');
  };
  // The open sessions: what each one is about, where it runs and what it is doing
  const LIVE = [['claude', 'Checkout rewrite', 'shop-api · Terminal', 0], ['claude', 'Search page', 'docs-site · VS Code', 1], ['codex', 'Login screen', 'mobile-app · VS Code', 1], ['claude', 'design-tokens', 'iTerm2', 2]];
  const sessions = LIVE.map(([brand, title, place, state], i) =>
    `<div class="mock-live"><img src="images/${brand}-mark.svg" alt=""><p><b>${title}</b><span>${place} · ${w.ago[i]}</span></p><i class="state-${state}"></i><span>${w.states[state]}</span></div>`).join('');
  // The three tabs, with a dot while a session waits. Only the panel to click through has real buttons.
  const tabRow = (selected, buttons, tag = 'b') => '<div class="mock-tabs"><div>' + w.tabs.map((name, i) =>
    `<${tag}${tag === 'button' ? ` type="button" data-tab="${i}" aria-pressed="${i === selected}"` : ''}${i === selected ? ' class="on"' : ''}>${name}${i === 2 ? ` ${LIVE.length}<i></i>` : ''}</${tag}>`).join('') + `</div>${buttons}</div>`;

  // The Usage tab. The last seven days are the ones of the cost chart in features.js, a dollar is 2.4M tokens.
  const BRANDS = ['Claude', 'Codex'], usd = v => '$' + v.toFixed(2);
  const COSTS = [[6.4, 9.8, 12.1, 7.3, 3.2, 8.9, 7.1], [3.1, 4.6, 0, 6.2, 1.4, 8.3, 5.8]];
  const MONTH = COSTS.map((days, b) => [...Array.from({ length: 23 }, (_, i) => (i * (b ? 5 : 7) + 3) % 11 * (b ? .6 : .95)), ...days]);
  const MODELS = [[['Opus 5.6', .7], ['Sonnet 5.6', .3]], [['GPT-6.3 Astra', .75], ['GPT-6.2 Sol', .25]]];
  const CACHES = [[0, 'Search page', w.warm('10:36'), 'warm'], [1, 'Login screen', w.cached('94%'), ''], [0, 'design-tokens', w.cold('238K'), 'cold']];
  const FLAME = '<svg viewBox="0 0 24 24" fill="#FF9500"><path d="M12.6 2c.5 3.200-1 4.900-2.700 6.800C8 10.900 5.500 12.700 5.500 16a6.500 6.500 0 0 0 13 0c0-2.600-1.200-4.700-2.600-6.300-.2 1.400-.8 2.300-1.700 2.900C14.700 8.700 14.900 4.700 12.600 2Z"/></svg>';
  const SNOW = '<svg viewBox="0 0 24 24" fill="none" stroke="#808080" stroke-width="1.6" stroke-linecap="round"><path d="M12 3v18M4.200 7.500l15.600 9M19.800 7.500l-15.600 9M9.500 4.500 12 7l2.500-2.500M9.500 19.500 12 17l2.500 2.500"/></svg>';
  const UPDOWN = '<svg viewBox="0 0 8 12" fill="none" stroke="currentColor" stroke-width="1.500" stroke-linecap="round" stroke-linejoin="round"><path d="M1.500 4 4 1.500 6.500 4M1.500 8 4 10.500 6.500 8"/></svg>';
  const menu = (name, options, chosen) => `<label class="mock-menu">${options[chosen]}${UPDOWN}<select data-pick="${name}" aria-label="${options.join(', ')}">` +
    options.map((option, i) => `<option value="${i}"${i === chosen ? ' selected' : ''}>${option}</option>`).join('') + '</select></label>';
  // Without the cache list on the homepage, where it would leave a gap under the shorter tabs.
  // state.only: 0 both, 1 Claude, 2 Codex. state.period: 0 today, 1 yesterday, 2 the last 30 days.
  const usage = ({ only = 0, period = 0, mono } = {}, cache = false) => {
    const shown = [0, 1].filter(b => !only || only === b + 1), days = period === 2 ? MONTH : COSTS, count = days[0].length;
    const color = b => mono ? `rgba(0,0,0,${b ? .35 : .75})` : b ? '#2F88FF' : '#E07A55';
    const cost = b => period === 2 ? days[b].reduce((sum, v) => sum + v, 0) : days[b][count - 1 - period];
    const total = shown.reduce((sum, b) => sum + cost(b), 0), tokens = `${Math.round(total * 2.4)}M`;
    const most = Math.max(...days[0].map((_, i) => shown.reduce((sum, b) => sum + days[b][i], 0)));
    const day = i => new Date(2026, 11, 17 + i).toLocaleDateString(w === WORDS.en ? 'en' : document.documentElement.lang, { weekday: 'short' });
    return `<div class="mock-sum"><strong>${usd(total)}</strong><span>${only || period === 2 ? tokens : w.amount(tokens)}</span>${menu('only', [w.all, ...BRANDS], only)}${menu('period', [w.now, w.yesterday, w.month], period)}</div>` +
      `<div class="mock-chart${period === 2 ? ' month' : ''}">${days[0].map((_, i) => `<div${period === 2 || i === count - 1 - period ? ' class="now"' : ''}><p>${[...shown].reverse().filter(b => days[b][i]).map(b => `<u style="height:${days[b][i] / most * 100}%;background:${color(b)}"></u>`).join('')}${shown.some(b => days[b][i]) ? '' : '<u style="height:2px;background:rgba(0,0,0,.4)"></u>'}</p>${period === 2 ? '' : `<span>${day(i)}</span>`}</div>`).join('')}</div>` +
      shown.map(b => `<div class="mock-split">${only ? '' : `<p class="on"><i style="background:${color(b)}"></i><b>${BRANDS[b]}</b><b>${usd(cost(b))}</b></p>`}${MODELS[b].map(([name, share]) => `<p><span>${name}</span><span>${share * 100}%</span><span>${usd(cost(b) * share)}</span></p>`).join('')}</div>`).join('') +
      `<p class="mock-hint">${w.prices}</p>` + (!cache ? '' : `<hr><b class="mock-title">${w.cache}</b>` +
      CACHES.filter(([b]) => shown.includes(b)).map(([b, title, note, state]) => `<div class="mock-live"><img src="images/${BRANDS[b].toLowerCase()}-mark.svg" alt=""><p><b>${title}</b><span>${note}</span></p>${state === 'warm' ? FLAME : state ? SNOW : ''}</div>`).join(''));
  };
  document.querySelectorAll('[data-panel]').forEach(el => {
    const detailed = el.dataset.panel === 'detailed', [claude, codex, copilot] = SETS[detailed ? 'both' : el.dataset.panel];
    el.classList.add('mock-panel');
    // Without Claude and Codex there is no usage and no session, so no tabs either
    if (el.dataset.panel === 'tools') {
      el.innerHTML = `<div dir="ltr">${section(claude, 'Cursor', 'Pro', REFRESH + GEAR)}<hr>${section(codex, 'Gemini', '')}<hr>${section(copilot, 'GitHub Copilot', 'Business')}</div>`;
      return;
    }
    el.innerHTML = `<div dir="ltr">${tabRow(0, REFRESH + GEAR)}${services(claude, codex, detailed ? { list: 2 } : {})}</div>`;
    // Under the title, as long as the service is slow or down
    if (el.dataset.panel === 'status') el.querySelector('.mock-head').insertAdjacentHTML('afterend', `<div class="mock-status"><i></i><b>${w.down}</b><span>${w.since} ›</span></div>`);
  });

  document.querySelectorAll('[data-live]').forEach(el => {
    el.classList.add('mock-panel');
    el.innerHTML = `<div dir="ltr">${tabRow(2, REFRESH + GEAR)}${sessions}</div>`;
  });

  document.querySelectorAll('[data-usage]').forEach(el => {
    const state = {}, draw = () => { el.innerHTML = `<div dir="ltr">${tabRow(1, REFRESH + GEAR)}${usage(state, true)}</div>`; };
    el.classList.add('mock-panel');
    el.addEventListener('change', e => {
      const { pick } = e.target.dataset;
      state[pick] = +e.target.value;
      draw();
      el.querySelector(`[data-pick=${pick}]`).focus({ preventScroll: true });
    });
    draw();
  });

  // The desktop widgets (TokenWatchWidget/WidgetViews.swift), in the sizes s, m and l. Names and texts are the
  // ones of the Mac's widget gallery. Today and the last 7 and 30 days are the costs of the Usage tab.
  const GALLERY = {
    en: { all: 'All Widgets', drag: 'Drag a widget to the desktop...', done: 'Done', days7: '7 Days', over: n => `${n}% over pace`, under: n => `${n}% under pace`,
      limit: ['Limit', 'One limit as a ring.'], limits: ['Limits', 'The limits of one account or of all.'], switcher: ['Switcher', 'One account at a time, with buttons to switch.'], cost: ['Cost', 'Today, the last 30 days or the credits left.'], history: ['Cost History', 'What every day cost, with totals.'], pace: ['Pace', 'A limit next to an even pace.'], pace2: ['Pace of Two Limits', 'Both limits of an account next to an even pace.'], activity: ['Token Activity', 'How busy every day was.'] },
    ja: { all: 'すべて', drag: 'ウィジェットをデスクトップにドラッグ...', done: '完了', days7: '7日間', over: n => `ペースより${n}%多い`, under: n => `ペースより${n}%少ない`,
      limit: ['上限', '上限を1つリングで表示します。'], limits: ['上限の一覧', '1つまたはすべてのアカウントの上限を表示します。'], switcher: ['切り替え', 'アカウントを1つずつ表示し、ボタンで切り替えます。'], cost: ['料金', '今日、過去30日間、または残りクレジットを表示します。'], history: ['料金の履歴', '毎日の料金と合計を表示します。'], pace: ['ペース', '上限を一定のペースと比べて表示します。'], pace2: ['2つの上限のペース', 'アカウントの2つの上限を一定のペースと比べて表示します。'], activity: ['トークンの利用状況', '毎日の使用状況を表示します。'] },
    ko: { all: '모든 위젯', drag: '위젯을 데스크탑으로 드래그...', done: '완료', days7: '7일', over: n => `적정량보다 ${n}% 많음`, under: n => `적정량보다 ${n}% 적음`,
      limit: ['한도', '한도 하나를 링으로 표시합니다.'], limits: ['한도 목록', '계정 하나 또는 모든 계정의 한도를 표시합니다.'], switcher: ['계정 전환', '계정을 하나씩 표시하고 버튼으로 전환합니다.'], cost: ['비용', '오늘, 지난 30일 또는 남은 크레딧을 표시합니다.'], history: ['비용 기록', '날마다의 비용과 합계를 표시합니다.'], pace: ['사용 속도', '한도를 일정한 속도와 비교해 표시합니다.'], pace2: ['두 한도의 사용 속도', '계정의 두 한도를 일정한 속도와 비교해 표시합니다.'], activity: ['토큰 활동', '날마다 얼마나 사용했는지 표시합니다.'] },
    'zh-CN': { all: '所有小组件', drag: '将小组件拖到桌面...', done: '完成', days7: '7 天', over: n => `比匀速多用 ${n}%`, under: n => `比匀速少用 ${n}%`,
      limit: ['限额', '用圆环显示一项限额。'], limits: ['所有限额', '显示一个或所有账户的限额。'], switcher: ['账户切换', '一次显示一个账户，用按钮切换。'], cost: ['费用', '显示今天、最近 30 天的费用或剩余点数。'], history: ['费用历史', '显示每天的费用和总计。'], pace: ['使用速度', '将一项限额与匀速使用对比。'], pace2: ['两项限额的使用速度', '将一个账户的两项限额与匀速使用对比。'], activity: ['Token 活动', '显示每天的使用情况。'] },
    'zh-TW': { all: '所有小工具', drag: '將小工具拖到桌面...', done: '完成', days7: '7 天', over: n => `比勻速多用 ${n}%`, under: n => `比勻速少用 ${n}%`,
      limit: ['限額', '用圓環顯示一項限額。'], limits: ['所有限額', '顯示一個或所有帳戶的限額。'], switcher: ['帳戶切換', '一次顯示一個帳戶，用按鈕切換。'], cost: ['費用', '顯示今天、最近 30 天的費用或剩餘點數。'], history: ['費用歷史', '顯示每天的費用和總計。'], pace: ['使用速度', '將一項限額與勻速使用對比。'], pace2: ['兩項限額的使用速度', '將一個帳戶的兩項限額與勻速使用對比。'], activity: ['Token 活動', '顯示每天的使用情況。'] }
  };
  const g = GALLERY[document.documentElement.lang] || GALLERY.en;
  const mark = b => `<img src="images/${BRANDS[b].toLowerCase()}-mark.svg" alt="">`;
  const head = b => `<h4>${mark(b)}${BRANDS[b]}</h4>`;
  const titleOf = name => /weekly/i.test(name) ? w.week : /five/i.test(name) ? w.five : TEXT[name][0];
  const line = (name, time) => `<div class="mock-row"><p><b>${titleOf(name)}</b>${time ? `<span> · ${TEXT[name][1]}</span>` : ''}</p><span>${LIMITS[name].used}%</span>${barOf(name, {})}</div>`;
  const lines = (names, time) => `<div>${names.map(name => line(name, time)).join('')}</div>`;
  const column = (b, names, email) => `<div>${head(b)}${email ? `<p>${email}</p>` : ''}${lines(names)}</div>`;
  // What the last days cost, of one provider or (null) of both. The last seven days are the 197M tokens of the dashboard.
  const spent = (count, b) => [0, 1].filter(i => b == null || i === b).reduce((sum, i) => sum + MONTH[i].slice(-count).reduce((all, v) => all + v, 0), 0);
  const total = (title, count, b, dot = '') => { const cost = spent(count, b);
    return `<p class="total"><span>${dot}${title}</span><span><b>${usd(cost)}</b> · ${w.amount(Math.round(cost * (count === 7 ? 2.34 : 2.4)) + 'M')}</span></p>`; };
  const TINTS = ['#d97757', '#0a84ff'];
  // A column per day, Codex on top of Claude
  const columns = b => {
    const day = i => [1, 0].map(k => b == null || b === k ? MONTH[k][i] : 0), most = Math.max(...MONTH[0].map((_, i) => day(i)[0] + day(i)[1]));
    return `<div class="mock-days">${MONTH[0].map((_, i) => `<i>${day(i).map((v, k) => v ? `<u style="height:${(v / most * 100).toFixed(1)}%;background:${TINTS[1 - k]}"></u>` : '').join('') || '<u class="none"></u>'}</i>`).join('')}</div>`;
  };
  // How Claude's limits filled up until now, next to the straight line that would use them up exactly at the reset
  const COURSE = { five: [0, 6, 11, 24, 30, 33, 42], weekly: [0, 8, 19, 27, 27, 44, 58, 61, 70, 78] };
  const pace = (name, W, H) => {
    const { color, passed } = LIMITS[name], course = COURSE[name], foot = H - 1;
    const at = course.map((used, i) => [passed * i / (course.length - 1) * W, foot - used / 100 * (H - 6)].map(v => v.toFixed(1)).join(' '));
    const [x, y] = at.at(-1).split(' ');
    return `<svg class="mock-pace" viewBox="0 0 ${W} ${H}" style="width:${W / 10}em;height:${H / 10}em" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="M0 ${foot + .5}H${W}" stroke="var(--w-track)"/>` +
      `<path d="M0 ${foot}L${W} 5" stroke="var(--w-soft)" stroke-width="1.5" stroke-dasharray="2 5" opacity=".8"/><path d="M${at.join('L')}V${foot}H0Z" fill="${color}" opacity=".18"/>` +
      `<path d="M${at.join('L')}" stroke="${color}" stroke-width="2.5"/><circle cx="${x}" cy="${y}" r="4.5" fill="${color}" stroke="var(--w-fill)" stroke-width="2"/></svg>`;
  };
  const paceText = name => { const { used, passed } = LIMITS[name], more = Math.round(used - passed * 100); return more > 0 ? g.over(more) : g.under(-more); };
  // The last twelve days are all active, the one before is not
  const level = i => { const n = (i * 7919 + 13) % 17; return i === 117 || (i < 117 && n < 5) ? 0 : 1 + (n + Math.floor(i / 9)) % 4; };
  const WIDGETS = {
    limit: () => {
      const { color, used } = LIMITS.weekly, length = 2 * Math.PI * 36, day = length / 7;
      return `${head(0)}<svg viewBox="0 0 80 80" fill="none"><g transform="rotate(-90 40 40)"><circle cx="40" cy="40" r="36" stroke="var(--w-track)" stroke-width="5" stroke-dasharray="${day * .82} ${day * .18}" stroke-dashoffset="${-day * .09}"/>` +
        `<circle cx="40" cy="40" r="36" stroke="${color}" stroke-width="8" stroke-linecap="round" stroke-dasharray="${length * used / 100} ${length}"/></g><text x="40" y="47" text-anchor="middle">${used}%</text></svg><p>${w.week} · ${w.days(3)}</p>`;
    },
    limits: size => size === 's' ? `<div class="mock-columns">${column(0, ['five', 'weekly'])}</div>`
      : size === 'm' ? `<div class="mock-columns two">${column(0, SETS.both[0])}${column(1, SETS.both[1])}</div>`
      : `<div class="mock-columns two">${column(0, SETS.both[0], 'work@example.com')}${column(1, SETS.both[1], 'work@example.com')}${column(0, ['five2', 'weekly2'], 'home@example.com')}${column(1, ['xFive2', 'xWeekly2'], 'home@example.com')}</div>${total(w.now, 1)}${total(w.month, 30)}`,
    // The marks at the top switch the account, like in the app
    switcher: (size, b = 0) => `<h4>${size === 's' ? '' : mark(b)}${BRANDS[b]}<span class="mock-pick">${[0, 1].map(i => `<i data-brand="${i}"${i === b ? ' class="on"' : ''}>${mark(i)}</i>`).join('')}</span></h4>` +
      lines(size === 'm' ? SETS.both[b].slice(0, 2) : SETS.both[b], size !== 's') +
      (size === 'l' ? columns(b) : '') + (size === 's' ? '' : total(w.now, 1, b)) + (size === 'l' ? total(w.month, 30, b) : ''),
    cost: () => `<h4>${w.now}</h4><strong>${usd(spent(1))}</strong><p>${w.tokens}<br>${w.sessions}</p>`,
    history: size => columns() + total(w.now, 1) + (size === 'l' ? total(g.days7, 7) : '') + total(w.month, 30) +
      (size === 'l' ? '<hr>' + BRANDS.map((name, b) => total(name, 30, b, `<i style="background:${TINTS[b]}"></i>`)).join('') : ''),
    pace: () => `<div class="mock-next"><div>${head(0)}<strong>${LIMITS.weekly.used}%</strong><p><b>${paceText('weekly')}</b></p><p>${w.week} · ${w.days(3)}</p></div>${pace('weekly', 150, 132)}</div>`,
    pace2: () => head(0) + ['five', 'weekly'].map(name => `<div class="mock-next"><div><p><b>${titleOf(name)}</b><b>${LIMITS[name].used}%</b></p><p>${paceText(name)}</p></div>${pace(name, 146, 48)}</div>`).join(''),
    activity: () => `<h4>${w.activity}<span>${w.streak}</span></h4><div class="mock-squares">${Array.from({ length: 19 * 7 - 3 }, (_, i) => `<i data-level="${level(i)}"></i>`).join('')}</div>`
  };
  const widget = (name, size) => `<div class="mock-widget ${name} size-${size}" data-size="${size}">${WIDGETS[name](size)}</div>`;
  document.addEventListener('click', e => {
    const chosen = e.target.closest('.mock-pick [data-brand]');
    if (!chosen) return;
    const shown = chosen.closest('.mock-widget');
    shown.innerHTML = WIDGETS.switcher(shown.dataset.size, +chosen.dataset.brand);
  });

  document.querySelectorAll('[data-widgets]').forEach(el => {
    el.classList.add('mock-widgets');
    const all = [['limit', 's'], ['limits', 'm'], ['cost', 's'], ['history', 'm'], ['switcher', 's'], ['pace', 'm'], ['limits', 's'], ['activity', 'm']];
    el.innerHTML = '<div dir="ltr">' + (el.dataset.widgets === 'few' ? all.slice(2, 4) : all)
      .map(([name, size]) => widget(name, size)).join('') + '</div>';
  });

  document.querySelectorAll('[data-appearance]').forEach(el => {
    const buttons = [...el.querySelectorAll('.tabs button')], stage = el.querySelector('.stage');
    buttons.forEach((button, i) => button.addEventListener('click', () => {
      buttons.forEach(b => b.setAttribute('aria-pressed', b === button));
      stage.classList.toggle('dark', i === 1);
    }));
  });

  document.querySelectorAll('[data-gallery]').forEach(el => {
    const rows = [[['cost', 's'], ['history', 'm'], ['history', 'l']], [['limits', 's'], ['limits', 'm'], ['limits', 'l']], [['switcher', 's'], ['switcher', 'm'], ['switcher', 'l']],
      [['limit', 's'], ['pace', 'm'], ['pace2', 'm']], [['activity', 'm']]];
    el.classList.add('mock-gallery');
    el.innerHTML = '<div dir="ltr"><aside><p><svg viewBox="0 0 12 12" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"><circle cx="5" cy="5" r="3.5"/><path d="M7.700 7.700 10.500 10.5"/></svg>usage</p>' +
      `<span><svg viewBox="0 0 18 18" fill="currentColor"><rect x="2" y="2" width="6" height="6" rx="1.8"/><rect x="10" y="2" width="6" height="6" rx="1.8"/><rect x="2" y="10" width="6" height="6" rx="1.8"/><rect x="10" y="10" width="6" height="6" rx="1.8"/></svg>${g.all}</span>` +
      '<span class="on"><img src="images/icon.png" alt="">TokenWatch</span></aside>' +
      `<div class="mock-pane"><h3>TokenWatch</h3><div class="mock-scroll"><div><div>${rows.map(row => `<div>${row.map(([name, size]) => `<figure class="tile-${size}">${widget(name, size)}<figcaption><b>${g[name][0]}</b><span>${g[name][1]}</span></figcaption></figure>`).join('')}</div>`).join('')}</div></div></div></div>` +
      `<footer><span>${g.drag}</span><b>${g.done}</b></footer></div>`;
  });

  // The same menu bar and panel, to click through. What it can do is what the app does: the rings open and close
  // the panel, the tabs switch, the limits go between time left and reset time, refresh makes the bars breathe,
  // and the gear shows the display settings, which change the menu bar and the panel at once.
  const APPLE = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12.152 6.896c-.948 0-2.415-1.078-3.96-1.04-2.04.027-3.91 1.183-4.961 3.014-2.117 3.675-.546 9.103 1.519 12.09 1.013 1.454 2.208 3.09 3.792 3.039 1.52-.065 2.09-.987 3.935-.987 1.831 0 2.35.987 3.96.948 1.637-.026 2.676-1.48 3.676-2.948 1.156-1.688 1.636-3.325 1.662-3.415-.039-.013-3.182-1.221-3.22-4.857-.026-3.04 2.48-4.494 2.597-4.559-1.429-2.09-3.623-2.324-4.39-2.376-2-.156-3.675 1.09-4.61 1.09zM15.53 3.83c.843-1.012 1.4-2.427 1.245-3.83-1.207.052-2.662.805-3.532 1.818-.78.896-1.454 2.338-1.273 3.714 1.338.104 2.715-.688 3.559-1.701"/></svg>';
  document.querySelectorAll('[data-try]').forEach(el => {
    const view = { theme: 2 }, [claude, codex] = SETS.both;
    let settings = false, open = true, tab = 0;
    el.className = 'mock-mac';
    el.innerHTML = `<div class="mock-macbar">${APPLE}<strong>${w.finder || 'Finder'}</strong>` +
      `<button type="button" aria-label="TokenWatch" data-do="open"><span data-rings="both"></span></button><span>${w.day} 9:41</span></div>` +
      '<div class="mock-drop"><div class="mock-panel" aria-hidden="true"></div><div class="mock-panel" aria-hidden="true"></div><div class="mock-panel"></div></div>';
    const [size, size2, panel] = el.querySelectorAll('.mock-panel'), rings = el.querySelector('[data-rings]'), item = el.querySelector('[data-do=open]');
    const icon = (name, label, svg) => `<button type="button" data-do="${name}" aria-label="${label}"${name === 'settings' ? ` aria-pressed="${settings}"` : ''}>${svg}</button>`;
    const toggle = name => `<label>${w[name]}<input type="checkbox" role="switch" data-set="${name}"${view[name] ? ' checked' : ''}></label>`;
    const draw = () => {
      view.mono = view.theme === 0;
      view.ramp = view.theme === 2;
      drawRings(rings, view);
      item.setAttribute('aria-expanded', open);
      panel.classList.toggle('closed', !open);
      const buttons = icon('refresh', w.refresh, REFRESH) + icon('settings', w.settings, GEAR);
      panel.innerHTML = '<div dir="ltr">' + (settings
        ? `<div class="mock-head"><b>${w.display}</b>${buttons}</div><div class="mock-settings"><div>${w.theme}<span role="group" aria-label="${w.theme}">` +
          w.themes.map((name, i) => `<button type="button" data-theme="${i}" aria-pressed="${i === view.theme}">${name}</button>`).join('') +
          `</span></div>${toggle('left')}${toggle('marker')}<div>${w.list}${menu('list', w.lists, view.list || 0)}</div></div>`
        : tabRow(tab, buttons, 'button') + (tab === 2 ? sessions : tab ? usage(view) : services(claude, codex, view))) + '</div>';
      panel.querySelectorAll('.mock-list').forEach(list => { list.tabIndex = 0; list.setAttribute('role', 'button'); });
    };
    // The two tallest tabs, unseen, keep the place, so nothing on the page moves
    size2.innerHTML = `<div dir="ltr">${tabRow(1, REFRESH + GEAR)}${usage()}</div>`;
    size2.inert = true;
    const reserve = () => { size.innerHTML = `<div dir="ltr">${tabRow(0, REFRESH + GEAR)}${services(claude, codex, { list: view.list })}</div>`; };
    reserve();
    const act = (e, key) => {
      const button = e.target.closest('[data-do], [data-theme], [data-tab], .mock-list');
      if (!button) return;
      const { theme, tab: chosen } = button.dataset, what = button.dataset.do;
      // Put the keyboard back where it was after the panel is drawn again
      const again = theme ? `[data-theme="${theme}"]` : chosen ? `[data-tab="${chosen}"]` : what ? `[data-do=${what}]` : '.mock-list';
      if (what === 'refresh') {
        panel.classList.add('busy');
        setTimeout(() => panel.classList.remove('busy'), 1400);
        return;
      }
      if (what === 'open') { open = !open; settings = false; }
      else if (what === 'settings') settings = !settings;
      else if (theme) view.theme = +theme;
      else if (chosen) tab = +chosen;
      else view.dates = !view.dates;
      // Every opening starts on the limits and the time left, like the app
      if (what === 'open') { view.dates = false; tab = 0; }
      // and a tab always shows both services and today
      if (what === 'open' || chosen) view.only = view.period = 0;
      draw();
      if (key || button.matches(':focus-visible') || document.activeElement === document.body) el.querySelector(again)?.focus({ preventScroll: true });
    };
    el.addEventListener('click', act);
    el.addEventListener('keydown', e => {
      if (e.target.matches('.mock-list') && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); act(e, true); }
    });
    el.addEventListener('change', e => {
      const { set, pick } = e.target.dataset;
      if (pick) {
        view[pick] = +e.target.value;
        if (pick === 'list') reserve();
        draw();
        el.querySelector(`[data-pick=${pick}]`).focus({ preventScroll: true });
        return;
      }
      view[set] = e.target.checked;
      drawRings(rings, view);
    });
    draw();
  });
})();
