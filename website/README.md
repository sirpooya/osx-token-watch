# TokenWatch Website

Product website for TokenWatch macOS application.

## Project Information

- **Tech Stack**: HTML5 + plain CSS + Vanilla JS, no build step (`legal.html` and `privacy.html` still load Tailwind from its CDN)
- **Deployment**: GitHub Pages, with `.github/workflows/website.yml`
- **Languages**: English (main), Simplified Chinese, Traditional Chinese, Japanese, Korean, Persian
- **Website URL**: https://sirpooya.github.io/osx-token-watch/

## Directory Structure

```
website/
├── index.html              # English homepage (main version)
├── index.zh-cn.html        # Simplified Chinese
├── index.zh-tw.html        # Traditional Chinese
├── index.ja.html           # Japanese
├── index.ko.html           # Korean
├── index.fa.html           # Persian (right to left)
├── features*.html          # All features, one file per language like the homepage
├── legal.html              # Legal notice (JP/EN/FA)
├── privacy.html            # Privacy policy (5 languages)
├── css/
│   ├── site.css            # Homepages and features pages
│   ├── features.css        # Features pages
│   ├── windows.css         # The Insights windows, on the homepages and the features pages
│   └── custom.css          # Legal and privacy pages
├── js/
│   ├── main.js             # Closes the language menu
│   ├── mock.js             # Draws the app's panel, its menu bar rings, the menu bar preview and the widgets
│   ├── features.js         # Draws the Insights windows, and the dashboard section of the homepages
│   ├── i18n.js             # Multi-language switching
│   └── translations-privacy.js  # Privacy page translations
├── images/
│   ├── icon.png            # App icon
│   ├── og-image.png        # Social sharing image
│   ├── providers/          # Logos of the providers beside Claude and Codex, and of the ones coming soon
│   └── *-mark.svg          # Claude and Codex marks in the drawn panel
├── favicon.ico
├── robots.txt
└── .gitignore
```

## Multi-Language Strategy

### Homepage: Multi-Page Approach
- Each language has its own HTML file
- Benefits: Perfect SEO, optimal performance, zero JS dependency
- Main version: `index.html` (English)
- A new language also goes into the language menu, `hreflang` and the redirect script of every other page, and into `WORDS` in `js/mock.js`

### Legal Pages: Single-Page + JS Switching
- `legal.html`: Japanese/English/Persian, `legal.html#fa` opens Persian
- `privacy.html`: 5-language switching (EN/ZH-CN/JA/ZH-TW/FA), `privacy.html?lang=fa` opens Persian
- Benefits: Better UX, no need for SEO (noindex set)

## Local Development

### Start Local Server

```bash
cd website
python3 -m http.server 8000
```

Visit: http://localhost:8000

### Test URLs
- Homepage: http://localhost:8000/
- Features: http://localhost:8000/features.html
- Legal Notice: http://localhost:8000/legal.html
- Privacy Policy: http://localhost:8000/privacy.html

## Deployment to GitHub Pages

Push the change, then run the workflow. It never runs on a push.

```bash
gh workflow run website.yml
```

- It publishes this folder as it is, without `functions/`, which only works on Cloudflare.
- `legal.html` and the links to it are left out while the page still has `[NAME_PLACEHOLDER]`, `[ADDRESS_PLACEHOLDER]` or `[EMAIL_PLACEHOLDER]` in it. Fill them in and the page is published too.
- All links have to be relative, because the site lives under `/osx-token-watch/`.

## Content Updates

### Add or Change a Feature
1. Change the text in all six `features*.html` files, and the homepages if it is mentioned there
2. Icons come from Iconly as inline SVG, no emojis

### App Pictures
There are no screenshots. `js/mock.js` and `js/features.js` draw the app with sample figures, so a
change in the app's look is made there once for all languages. Only `images/og-image.png` is a picture.

## Performance Optimization

### Performance Targets
Run Lighthouse test (https://pagespeed.web.dev/):
- Performance: ≥ 90
- Accessibility: ≥ 90
- Best Practices: ≥ 90
- SEO: ≥ 90

## Compliance

### Legal Notice (legal.html)
- Address placeholder: Use `[ADDRESS_PLACEHOLDER]` in source
- noindex configured: `<meta name="robots" content="noindex, nofollow">`
- Japanese, English and Persian versions provided

### Privacy Policy (privacy.html)
- Core principle: "We do not collect any user data"
- Local storage explanation
- Keychain encryption details
- 5-language support

## FAQ

### Q: Why not use React/Vue frameworks?
A: For simplicity and performance. Static HTML and CSS are sufficient, fastest loading speed, no build step, and easy for AI to maintain.

### Q: How to add more languages?
A: Create new HTML file (e.g., `index.ko.html` for Korean) and copy from `index.html`, then translate all text content.

## Technical Support

For issues or questions:
- GitHub Issues: https://github.com/sirpooya/osx-token-watch/issues

---

**Last Updated**: December 23, 2026
**Maintainer**: Pooya Kamel
