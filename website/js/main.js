// The language menu closes on a click outside it and on Escape
const closeLanguageMenu = () => document.querySelectorAll('.lang-menu[open]').forEach(menu => { menu.open = false; });
document.addEventListener('click', e => { if (!e.target.closest('.lang-menu')) closeLanguageMenu(); });
document.addEventListener('keydown', e => { if (e.key === 'Escape') closeLanguageMenu(); });
