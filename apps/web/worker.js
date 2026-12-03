const headers = {
  'content-type': 'text/html; charset=utf-8',
  'cache-control': 'no-store',
  'x-content-type-options': 'nosniff',
  'referrer-policy': 'no-referrer',
  'x-robots-tag': 'noindex',
  'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; img-src data:; frame-ancestors 'none'; base-uri 'none'",
};

const layouts = new Map([
  ['atelier', 'Atelier'], ['editorial', 'Editorial'], ['horizon', 'Horizon'],
  ['signal', 'Signal'], ['portrait', 'Portrait'], ['signature', 'Signature'],
]);
const cardIdPattern = '[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}';
const cardRoute = new RegExp('^/c/(' + cardIdPattern + ')(?:/(contact\\.vcf|hello))?/?$', 'i');

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (mark) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[mark]);
}

function webLink(value, host) {
  if (typeof value !== 'string' || !value) return null;
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && !url.username && !url.password &&
      (!host || url.hostname === host) ? url.href : null;
  } catch {
    return null;
  }
}

function socialLabel(url) {
  switch (new URL(url).hostname) {
    case 'linkedin.com':
    case 'www.linkedin.com': return 'LinkedIn';
    case 'facebook.com':
    case 'www.facebook.com':
    case 'm.facebook.com': return 'Facebook';
    case 'instagram.com':
    case 'www.instagram.com': return 'Instagram';
    case 'tiktok.com':
    case 'www.tiktok.com': return 'TikTok';
    case 'youtube.com':
    case 'www.youtube.com':
    case 'youtu.be': return 'YouTube';
    case 'github.com': return 'GitHub';
    default: return new URL(url).hostname.replace(/^www\./, '');
  }
}

function jpegBase64(value, limit) {
  return typeof value === 'string' && value.length <= limit &&
    /^\/9j\/[A-Za-z0-9+/]*={0,2}$/.test(value) ? value : null;
}

function emailAddress(value) {
  return typeof value === 'string' && value.length <= 160 &&
    /^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$/.test(value) ? value : null;
}

function digits(value) {
  return String(value ?? '').trim().replace(/[ .()-]/g, '');
}

function phoneNumber(value) {
  const phone = digits(value);
  return /^\+?\d{5,20}$/.test(phone) ? phone : null;
}

function whatsApp(value) {
  const phone = digits(value);
  return /^\+[1-9]\d{7,14}$/.test(phone) ? 'https://wa.me/' + phone.slice(1) : null;
}

function vcardText(value) {
  return String(value ?? '').replaceAll('\\', '\\\\')
    .replace(/\r\n|\n|\r/g, '\\n').replace(/[,;]/g, '\\$&');
}

// vCard continuation lines start with a space and count UTF-8 octets.
function foldVcardLine(line) {
  if (/^[\x00-\x7f]*$/.test(line)) {
    let folded = line.slice(0, 75);
    for (let position = 75; position < line.length; position += 74) {
      folded += '\r\n ' + line.slice(position, position + 74);
    }
    return folded;
  }
  let folded = '';
  let width = 0;
  for (const character of line) {
    const point = character.codePointAt(0);
    const size = point < 0x80 ? 1 : point < 0x800 ? 2 : point < 0x10000 ? 3 : 4;
    if (width + size > 75) {
      folded += '\r\n ';
      width = 1;
    }
    folded += character;
    width += size;
  }
  return folded;
}

function vcard(card, links) {
  return [
    'BEGIN:VCARD', 'VERSION:3.0',
    `FN:${vcardText(card.name)}`,
    `N:${vcardText(card.name)};;;;`,
    card.title && `TITLE:${vcardText(card.title)}`,
    card.company && `ORG:${vcardText(card.company)}`,
    links.phone && `TEL;TYPE=CELL:${links.phone}`,
    links.email && `EMAIL;TYPE=INTERNET:${vcardText(links.email)}`,
    card.design?.address && `ADR;TYPE=WORK:;;${vcardText(card.design.address)};;;;`,
    ...links.profiles.map((url) => `URL:${vcardText(url)}`),
    links.portrait && `PHOTO;ENCODING=b;TYPE=JPEG:${links.portrait}`,
    'END:VCARD',
  ].filter(Boolean).map(foldVcardLine).join('\r\n') + '\r\n';
}

const styles = `
*{box-sizing:border-box}
:root{color-scheme:light;--paper:#f5f3ff;--ink:#261e39;--muted:#615871;--line:#e1daef;--mint:#e7defa;--surface:#fdfcff;--gold:#ffd8b7}
body{margin:0;min-height:100dvh;background:radial-gradient(ellipse at 96% 2%,#ffd8b7ac,transparent 34%),linear-gradient(135deg,#eee6ff,#f7f5ff 52%,#e6f1fa);color:var(--ink);font:16px/1.5 system-ui,sans-serif}
main{max-width:568px;margin:auto;padding:20px clamp(17px,5vw,29px) 48px}
header{display:flex;align-items:center;gap:9px;margin:1px 0 17px;font-size:19px;font-weight:810;letter-spacing:-.035em}
.mark{background:var(--ink);color:var(--gold);display:grid;place-items:center;width:32px;height:32px;border-radius:11px;font-weight:800}
.profile,.welcome{border:1px solid var(--line);border-radius:26px;background:var(--surface);overflow:hidden}
.identity{position:relative;text-align:center;padding:29px 20px 14px;isolation:isolate}
.identity::before{content:'';position:absolute;top:0;left:0;right:0;height:89px;z-index:-1;background:
 repeating-radial-gradient(circle at 15% -23%,#bad8c9 0px,#bad8c9 1px,var(--mint) 2px,var(--mint) 13px);
 border-bottom:1px solid #cedfd5}
.identity.covered::before{background:linear-gradient(20deg,#17133348,#17133310),var(--profile-cover) center var(--profile-focal)/cover no-repeat}
.identity.covered::before,.identity.forest::before,.identity.sunset::before{height:106px}
.identity.forest::before{background:linear-gradient(125deg,#193c33,#60856f)}
.identity.sunset::before{background:linear-gradient(125deg,#633328,#db9d67)}
.identity.forest.covered::before,.identity.sunset.covered::before{background:linear-gradient(20deg,#17133348,#17133310),var(--profile-cover) center var(--profile-focal)/cover no-repeat}
.avatar{width:100px;height:100px;margin:0 auto 14px;display:grid;place-items:center;border:4px solid var(--surface);border-radius:50%;
 background-color:var(--mint);background-image:var(--avatar,none);background-size:cover;background-position:center;
 box-shadow:0 5px 18px #19363320;font-size:31px;font-weight:790}
h1{margin:0;font-size:clamp(29px,7.8vw,40px);letter-spacing:-.055em;line-height:1.04;overflow-wrap:anywhere}
.role{margin:6px auto 0;color:var(--muted);font-weight:610;overflow-wrap:anywhere}
.chips{display:flex;align-items:center;justify-content:center;gap:7px;flex-wrap:wrap;margin-top:13px}
.chip{background:#f1f4eb;border-radius:999px;padding:5px 12px;font-size:13px;overflow-wrap:anywhere}
.actions{padding:0 16px 19px}
.save{display:flex;align-items:center;justify-content:center;margin-top:8px;min-height:44px;border:1px solid var(--line);border-radius:15px;
 color:var(--ink);text-decoration:none;font-weight:780}
a:focus-visible,summary:focus-visible,input:focus-visible,textarea:focus-visible{outline:3px solid #287255;outline-offset:3px}
.app-actions{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,170px),1fr));gap:8px}
.app-action{display:grid;place-items:center;min-height:46px;padding:8px 10px;border:1px solid var(--line);
 border-radius:13px;color:var(--ink);background:#f1f4eb;text-align:center;text-decoration:none;font-weight:700}
.app-action.primary{color:white;background:#5340a1;border-color:#5340a1}
.app-hint{margin:7px 0 0;color:var(--muted);font-size:13px;text-align:center}
.greeting-options{display:flex;justify-content:flex-end;flex-wrap:wrap;gap:8px 16px;margin-top:3px}
.greeting-options a{display:inline-flex;align-items:center;min-height:44px;color:var(--ink);font-size:14px;font-weight:650}
.save:hover,.app-action:not(.primary):hover{background:#e7eee3}
.quick{display:flex;justify-content:center;flex-wrap:wrap;gap:9px;margin-top:14px}
.quick a{width:70px;text-align:center;padding:4px;border-radius:11px;text-decoration:none;color:var(--ink);
 font-size:12px;line-height:1.3;font-weight:620}
.quick a:hover{background:#f1f4eb}
.quick a span{display:grid;place-items:center;border-radius:50%;width:42px;height:42px;margin:0 auto 6px;
 font-size:18px;font-weight:650;background:var(--mint);color:var(--ink);position:relative}
.glyph-phone::before{content:'';width:18px;height:18px;background:currentColor;clip-path:polygon(13% 5%,32% 4%,44% 26%,34% 39%,42% 55%,55% 67%,67% 71%,78% 59%,95% 73%,94% 91%,85% 98%,64% 94%,44% 83%,26% 67%,12% 45%,5% 24%)}
.glyph-mail::before{content:'';width:17px;height:12px;border:1.5px solid currentColor;border-radius:2px}
.glyph-mail::after{content:'';width:8px;height:8px;position:absolute;top:13px;border:solid currentColor;border-width:0 1.5px 1.5px 0;transform:rotate(45deg)}
.links,.about,.design{margin-top:12px;border:1px solid var(--line);border-radius:16px;background:var(--surface);overflow:hidden}
.links a{color:var(--ink);text-decoration:none;min-height:49px;padding:8px 15px;display:flex;gap:12px;align-items:center;justify-content:space-between;font-weight:660}
.links a+a{border-top:1px solid var(--line)}.links a:hover{background:#f0f5ec}
.links small{width:8px;height:8px;flex:none;border:solid var(--muted);border-width:1.5px 1.5px 0 0;transform:rotate(45deg);margin-right:4px}
summary{min-height:50px;padding:12px 15px;cursor:pointer;font-weight:710;line-height:1.6}
summary:focus-visible{outline-offset:-4px}
.summary{font-size:12px;float:right;color:var(--muted);padding-top:2px}
dl{margin:0;padding:0 15px 14px;overflow-wrap:anywhere}dt{font-size:13px;color:var(--muted);font-weight:700}dd{margin:0 0 11px;white-space:pre-wrap}
.business-card{margin:0 12px 12px;padding:17px;display:grid;gap:6px;min-height:187px;color:white;border-radius:15px;
 background:#292343;align-content:space-between;overflow:hidden;isolation:isolate;position:relative;overflow-wrap:anywhere}
.business-card b{font-size:clamp(23px,7.5vw,37px);line-height:1.1;letter-spacing:-.03em}
.business-card span{font-size:13px}
.business-card .organization{font-size:11px;font-weight:780;text-transform:uppercase;letter-spacing:.085em}
.business-card .monogram{height:35px;width:35px;border-radius:9px;display:grid;place-items:center;
 background-color:#ddceff;color:#272344;font-weight:800;background-image:var(--avatar,none);background-size:cover;background-position:center}
.has-avatar .monogram{font-size:0}
.business-card.atelier{background:radial-gradient(circle at 89% 0,#8b65c5 0,#543b80 31%,#2c2350 58%)}
.business-card.editorial{background:linear-gradient(120deg,#f3edde 72%,#d5dfc8 72%);color:#293c32}
.business-card.editorial b,.business-card.signature b{font-family:Georgia,serif;font-weight:500}
.business-card.editorial .monogram{background-color:#d4dfc9;color:#293c32}
.business-card.signal{background:linear-gradient(122deg,#ffe9d6 72%,#ec8a63 72%,#a34731 85%);color:#492419}
.business-card.signal .monogram{background-color:#ffae80;color:#492419}
.business-card.horizon,.business-card.portrait{background:linear-gradient(20deg,#112b37,#43716b)}
.business-card.horizon::before,.business-card.portrait::before{content:'';position:absolute;inset:0;z-index:-1;
 background:linear-gradient(26deg,#14262bf0,#162d3448),var(--cover,none) center/cover}
.business-card.portrait{max-width:229px;margin:0 auto 12px;min-height:245px;text-align:center;justify-items:center;align-content:center;gap:10px}
.business-card.portrait .monogram{width:62px;height:62px;border-radius:50%;background-color:#cceaf0;color:#223845}
.business-card.signature{background:#211e1d;color:#faedcf;text-align:center;justify-items:center;outline:1px solid #b88e5b;outline-offset:-7px}
.business-card.signature .monogram{background-color:#ebc38a;color:#211e1d}
.welcome{padding:26px}.welcome p{margin-bottom:0;color:var(--muted)}
.back-link{display:inline-flex;align-items:center;min-height:44px;margin-bottom:10px;color:var(--ink);font-weight:650}
.hello{padding:clamp(16px,5vw,26px)}
.hello h1{font-size:clamp(27px,6.5vw,36px)}
.hello .hello-for{margin-top:6px;overflow-wrap:anywhere}
.hello-fields{display:grid;gap:8px;margin-top:18px}
.hello-fields label{font-weight:690}
.hello-fields input[type=url],.hello-fields textarea{width:100%;min-width:0;padding:10px 12px;
 border:1px solid var(--line);border-radius:12px;font:inherit;color:inherit;background:white}
.hello-fields textarea{min-height:108px;resize:vertical}
.hello-fields .remember-link{display:flex;align-items:center;gap:8px;min-height:44px;font-size:14px;font-weight:500}
.hello-fields .app-actions{margin-top:5px}
.hello-fields [hidden]{display:none}
.hello-fields p{margin:0;font-size:14px}
@media(max-width:350px){.quick{gap:3px}.quick a{width:61px}}
@media(min-width:700px){main{padding-top:39px}}
`;

function page(title, description, content, status = 200, head = false, script = '') {
  const nonce = script && !head ? crypto.randomUUID() : null;
  const pageHeaders = nonce ? {
    ...headers,
    'content-security-policy': headers['content-security-policy'] + "; script-src 'nonce-" + nonce + "'",
  } : headers;
  return new Response(head ? null : `<!doctype html><html lang="vi"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta property="og:type" content="profile"><meta property="og:title" content="${escapeHtml(title)}">
<meta property="og:description" content="${escapeHtml(description)}">
<title>${escapeHtml(title)}</title><style>${styles}</style></head>
<body><main><header><span class="mark" aria-hidden="true">I</span>I-card</header>${content}</main>
${nonce ? `<script nonce="${nonce}">${script}</script>` : ''}</body></html>`, {status, headers: pageHeaders});
}

function profileView(card, links, path, request, showInstallHint) {
  const design = card.design ?? {};
  const layout = layouts.has(design.layout) ? design.layout : null;
  const cover = layout === 'horizon' || layout === 'portrait'
    ? jpegBase64(design.cover, 254000) : null;
  const initials = card.name.trim().split(/\s+/).slice(-2)
    .map((word) => Array.from(word)[0] ?? '').join('').toUpperCase();
  const detail = [card.title, card.company].filter(Boolean).join(' · ');
  const contacts = [
    [links.phone && 'tel:' + links.phone, 'Gọi điện', 'phone', ''],
    [links.zalo, 'Zalo', '', 'Z'],
    [links.whatsapp, 'WhatsApp', '', 'W'],
    [links.email && 'mailto:' + encodeURIComponent(links.email).replace('%40', '@'), 'Email', 'mail', ''],
  ].filter(([href]) => href);
  const extraLinks = links.profiles.map((href) => [href, socialLabel(href)]);
  const info = [
    ['Ngành nghề / lĩnh vực', design.industry],
    ['Dịch vụ / chuyên môn', design.specialty],
    ['Địa chỉ', design.address],
    ['Giới thiệu', design.bio || design.tagline],
  ].filter(([, value]) => value);
  const profileCover = jpegBase64(design.profile_cover,254000);
  const backdrop = ['forest','sunset'].includes(design.profile_background) ? design.profile_background : '';
  const focal = typeof design.profile_focal === 'number' ? 50 + 50 * Math.max(-1,Math.min(1,design.profile_focal)) : 50;
  const profileStyle = profileCover ? `--profile-cover:url('data:image/jpeg;base64,${profileCover}');--profile-focal:${focal}%;` : '';
  const avatarStyle = links.portrait ? `--avatar:url('data:image/jpeg;base64,${links.portrait}');` : '';
  const coverStyle = cover ? `--cover:url('data:image/jpeg;base64,${cover}');` : '';
  const businessCard = layout ? `<details class="design" style="${coverStyle}">
    <summary>Xem danh thiếp <span class="summary">${layouts.get(layout)}</span></summary>
    <section class="business-card ${layout}${links.portrait ? ' has-avatar' : ''}">
      <span class="monogram" aria-hidden="true">${escapeHtml(initials)}</span>
      ${card.company ? `<span class="organization">${escapeHtml(card.company)}</span>` : ''}
      <b>${escapeHtml(card.name)}</b>
      ${card.title ? `<span>${escapeHtml(card.title)}</span>` : ''}
    </section></details>` : '';
  return `<div style="${avatarStyle}"><article class="profile">
    <div class="identity ${backdrop}${profileCover ? ' covered' : ''}" style="${profileStyle}">
      <div class="avatar" aria-hidden="true">${links.portrait ? '' : escapeHtml(initials)}</div>
      <h1>${escapeHtml(card.name)}</h1>
      ${card.title ? `<p class="role">${escapeHtml(card.title)}</p>` : ''}
      ${card.company || design.location ? `<div class="chips">
        ${[card.company, design.location].filter(Boolean).map((text) => `<span class="chip">${escapeHtml(text)}</span>`).join('')}
      </div>` : ''}
    </div>
    <section class="actions" aria-label="Thông tin liên hệ" ${greetingData(card.name, path.slice(3))}>
      <div class="app-actions">
        <a class="app-action primary" href="${escapeHtml(appSaveLink(path, request))}">Lưu vào I-card</a>
        ${links.email
          ? gmailLink(links.email, card.name, 'Kết bạn nhanh', 'app-action', request)
          : links.zalo ? zaloLink(links.zalo, path + '/hello#sao-chep', 'Kết bạn nhanh', 'app-action') : ''}
      </div>
      ${links.email || links.zalo ? `<div class="greeting-options">
        ${links.email && links.zalo ? zaloLink(links.zalo, path + '/hello#sao-chep', 'Chào qua Zalo') : ''}
        <a href="${path}/hello">Tự soạn</a>
      </div>` : ''}
      ${showInstallHint ? '<p class="app-hint" role="status">Cài I-card để lưu thẻ vào mục Đã nhận. Bạn có thể dùng Kết bạn nhanh ngay trên web.</p>' : ''}
      <a class="save" href="${path}/contact.vcf">Lưu vào danh bạ</a>
      ${contacts.length ? `<div class="quick">${contacts.map(([href, label, icon, mark]) =>
        `<a href="${escapeHtml(href)}"><span class="glyph-${icon}" aria-hidden="true">${mark}</span>${label}</a>`).join('')}</div>` : ''}
    </section>
  </article>
  ${extraLinks.length ? `<nav class="links" aria-label="Liên kết">${extraLinks.map(([href, label]) =>
    `<a href="${escapeHtml(href)}">${label}<small aria-hidden="true"></small></a>`).join('')}</nav>` : ''}
  ${info.length ? `<details class="about"><summary>Xem thêm</summary><dl>
    ${info.map(([label, value]) => `<dt>${label}</dt><dd>${escapeHtml(value)}</dd>`).join('')}
    </dl></details>` : ''}
  ${businessCard}</div>`;
}

function isAndroid(request) {
  return /Android/i.test(request.headers.get('user-agent') ?? '');
}

function appSaveLink(path, request) {
  const target = 'card/' + path.slice(3) + '?action=save';
  if (!isAndroid(request)) return 'icard://' + target;
  const fallback = new URL(path, request.url);
  fallback.searchParams.set('app', 'required');
  return 'intent://' + target + '#Intent;scheme=icard;S.browser_fallback_url=' +
    encodeURIComponent(fallback.href) + ';end';
}

function defaultGreeting(name) {
  return 'Chào ' + name + ', mình vừa xem danh thiếp của bạn trên I-card. Rất vui được làm quen!';
}

function greetingData(name, id) {
  return `data-greeting="${escapeHtml(defaultGreeting(name))}" data-recipient-id="${id.toLowerCase()}"`;
}

function gmailDestination(draft, android) {
  if (!android) return draft.href;
  const to = encodeURIComponent(draft.searchParams.get('to')).replace('%40', '@');
  const subject = encodeURIComponent(draft.searchParams.get('su'));
  const body = encodeURIComponent(draft.searchParams.get('body'));
  return 'intent:' + to + '?subject=' + subject + '&body=' + body +
    '#Intent;scheme=mailto;action=android.intent.action.SENDTO;package=com.google.android.gm;' +
    'S.browser_fallback_url=' + encodeURIComponent(draft.href) + ';end';
}

function gmailLink(email, name, label, className, request) {
  const draft = new URL('https://mail.google.com/mail/');
  draft.search = new URLSearchParams({
    view: 'cm',
    fs: '1',
    to: email,
    su: 'Lời chào từ I-card',
    body: defaultGreeting(name),
  }).toString();
  const android = isAndroid(request);
  return `<a class="${className}" data-greeting-gmail="${escapeHtml(draft.href)}"
    href="${escapeHtml(gmailDestination(draft, android))}"
    target="${android ? '_self' : '_blank'}" rel="noopener noreferrer">${label}</a>`;
}

function zaloLink(zalo, href, label, className = '') {
  return `<a class="${className}" data-greeting-zalo="${escapeHtml(zalo)}"
    href="${escapeHtml(href)}">${label}</a>`;
}

const greetingScript = String.raw`
${gmailDestination.toString()}
const sender = document.getElementById('sender-card');
const message = document.getElementById('greeting-message');
const remember = document.getElementById('remember-sender');
const status = document.getElementById('greeting-status');
const manualZalo = document.getElementById('greeting-zalo-manual');
const greeting = document.querySelector('[data-greeting]');
const cardPath = new RegExp('^/c/(${cardIdPattern})/?$', 'i');
const storageKey = 'icard-greeting-sender';

function canonicalSender(value) {
  try {
    const candidate = new URL(value);
    const match = cardPath.exec(candidate.pathname);
    if (candidate.origin === location.origin && !candidate.username && !candidate.password &&
        match && match[1].toLowerCase() !== greeting.dataset.recipientId) {
      return location.origin + '/c/' + match[1].toLowerCase();
    }
  } catch {
    // The optional address may be empty or incomplete.
  }
  return '';
}

function savedSender() {
  try {
    return canonicalSender(localStorage.getItem(storageKey) ?? '');
  } catch {
    return '';
  }
}

function rememberLink(link) {
  try {
    if (link && remember.checked) localStorage.setItem(storageKey, link);
    else localStorage.removeItem(storageKey);
  } catch {
    status.textContent = 'Trình duyệt chưa cho phép ghi nhớ liên kết.';
  }
}

if (sender) {
  sender.value = savedSender();
  remember.checked = Boolean(sender.value);
  sender.addEventListener('input', () => sender.setCustomValidity(''));
  sender.addEventListener('change', () => {
    const link = canonicalSender(sender.value.trim());
    if (link && remember.checked) rememberLink(link);
  });
  remember.addEventListener('change', () => {
    const link = canonicalSender(sender.value.trim());
    if (!remember.checked || link) rememberLink(link);
  });
}

function prepareGreeting() {
  let link = savedSender();
  if (sender) {
    const value = sender.value.trim();
    link = canonicalSender(value);
    sender.setCustomValidity(value && !link ? 'Nhập liên kết hồ sơ I-card của bạn trên trang này.' : '');
    if (!sender.reportValidity()) return null;
    sender.value = link;
    if (remember.checked) rememberLink(link);
  }
  const text = message?.value.trim() || greeting.dataset.greeting;
  return link ? text + '\n\nDanh thiếp của mình\n' + link : text;
}

function showZaloFallback(text) {
  status.textContent = 'Hãy sao chép lời chào rồi bấm Mở Zalo.';
  manualZalo.hidden = false;
  const copyText = document.getElementById('greeting-copy-text');
  copyText.value = text;
  copyText.focus();
  copyText.select();
}

if (manualZalo && location.hash === '#sao-chep') showZaloFallback(prepareGreeting());

for (const gmail of document.querySelectorAll('[data-greeting-gmail]')) {
  gmail.addEventListener('click', (event) => {
    const text = prepareGreeting();
    if (text === null) {
      event.preventDefault();
      return;
    }
    const draft = new URL(gmail.dataset.greetingGmail);
    draft.searchParams.set('body', text);
    gmail.href = gmailDestination(draft, gmail.target === '_self');
  });
}

for (const zalo of document.querySelectorAll('[data-greeting-zalo]')) {
  zalo.addEventListener('click', async (event) => {
    event.preventDefault();
    const text = prepareGreeting();
    if (text === null) return;
    try {
      await navigator.clipboard.writeText(text);
    } catch {
      if (manualZalo) {
        showZaloFallback(text);
      } else {
        location.assign(zalo.href);
      }
      return;
    }
    location.assign(zalo.dataset.greetingZalo);
  });
}
`;

function greetingView(card, links, id, request, head) {
  const path = '/c/' + id;
  const hasChannel = Boolean(links.email || links.zalo);
  return page('Tự soạn lời chào · I-card', 'Gửi lời chào từ I-card', head ? '' : `
    <a class="back-link" href="${path}">← Quay lại hồ sơ</a>
    <article class="welcome hello" ${greetingData(card.name, id)}>
      <h1>Tự soạn lời chào</h1>
      <p class="hello-for">Gửi lời chào đến <strong>${escapeHtml(card.name)}</strong></p>
      ${hasChannel ? `
      <div class="hello-fields">
        <label for="greeting-message">Lời chào</label>
        <textarea id="greeting-message" rows="4" maxlength="500">${escapeHtml(defaultGreeting(card.name))}</textarea>
        <label for="sender-card">Liên kết danh thiếp của bạn (tùy chọn)</label>
        <input id="sender-card" type="url" maxlength="250" autocapitalize="off" spellcheck="false" placeholder="https://…">
        <label class="remember-link"><input id="remember-sender" type="checkbox"> Ghi nhớ liên kết trên trình duyệt này</label>
        <div class="app-actions">
          ${links.email ? gmailLink(links.email, card.name, 'Soạn trên Gmail', 'app-action primary', request) : ''}
          ${links.zalo ? zaloLink(links.zalo, links.zalo, 'Sao chép và mở Zalo', links.email ? 'app-action' : 'app-action primary') : ''}
        </div>
        <p id="greeting-status" role="status"></p>
        ${links.zalo ? `<div id="greeting-zalo-manual" class="hello-fields" hidden>
          <label for="greeting-copy-text">Lời chào để sao chép</label>
          <textarea id="greeting-copy-text" rows="4" readonly></textarea>
          <a class="app-action" href="${escapeHtml(links.zalo)}">Mở Zalo</a>
        </div>` : ''}
      </div>` : '<p>Hồ sơ này chưa công khai địa chỉ email hoặc Zalo.</p>'}
    </article>`, 200, head, hasChannel ? greetingScript : '');
}

export default {
  async fetch(request, env) {
    const head = request.method === 'HEAD';
    if (!head && request.method !== 'GET') {
      return new Response(null, {status: 405, headers: {allow: 'GET, HEAD'}});
    }
    const url = new URL(request.url);
    const path = url.pathname;
    const route = cardRoute.exec(path);
    const missing = () => page('Danh thiếp không khả dụng', 'I-card',
      '<article class="welcome"><h1>Danh thiếp không khả dụng</h1><p>Kiểm tra lại liên kết đã nhận.</p></article>', 404, head);
    if (path === '/.well-known/assetlinks.json') {
      let entries;
      try {
        entries = JSON.parse(env.ICARD_ANDROID_ASSOCIATIONS ?? '[]');
      } catch {
        entries = [];
      }
      const relationships = (Array.isArray(entries) ? entries : []).slice(0, 6)
        .filter((item) => typeof item?.package_name === 'string' &&
          /^[a-zA-Z][a-zA-Z0-9_.]{2,120}$/.test(item.package_name) &&
          Array.isArray(item.sha256_cert_fingerprints))
        .map((target) => ({
          relation: ['delegate_permission/common.handle_all_urls'],
          target: {namespace: 'android_app', package_name: target.package_name,
            sha256_cert_fingerprints: target.sha256_cert_fingerprints.filter((x) =>
              typeof x === 'string' && /^[A-F0-9]{2}(?::[A-F0-9]{2}){31}$/i.test(x)).slice(0, 8)},
        })).filter((entry) => entry.target.sha256_cert_fingerprints.length);
      return new Response(head ? null : JSON.stringify(relationships), {
        headers: {'content-type': 'application/json; charset=utf-8', 'cache-control': 'public, max-age=300'},
      });
    }
    if (path === '/') {
      return page('I-card', 'Danh thiếp điện tử',
        '<article class="welcome"><h1>Danh thiếp điện tử</h1><p>Mở liên kết danh thiếp bạn nhận được để xem thông tin liên hệ.</p></article>', 200, head);
    }
    if (!route) return missing();
    try {
      const base = webLink(env.SUPABASE_URL);
      const key = env.SUPABASE_PUBLISHABLE_KEY;
      if (!base || !key?.startsWith('sb_publishable_')) throw new Error('Configuration');
      const query = (rpc) => fetch(new URL('/rest/v1/rpc/' + rpc, base), {
        method: 'POST',
        headers: {apikey: key, 'content-type': 'application/json'},
        body: JSON.stringify({p_card_id: route[1]}),
        signal: AbortSignal.timeout(5000),
      });
      let upstream = await query('icard_public_card_v2');
      if (upstream.status === 404) upstream = await query('icard_public_card');
      if (!upstream.ok) throw new Error('Database');
      const [card] = await upstream.json();
      if (!card) return missing();
      const profileUrls = Array.isArray(card.design?.links)
        ? card.design.links.slice(0, 8) : [card.design?.social, card.website];
      const links = {
        phone: phoneNumber(card.phone),
        zalo: webLink(card.zalo, 'zalo.me'),
        email: emailAddress(card.design?.email),
        profiles: [...new Set(profileUrls.filter((value) => typeof value === 'string' && value.length <= 200)
          .map((value) => webLink(value)).filter(Boolean))],
        whatsapp: whatsApp(card.design?.whatsapp),
        portrait: jpegBase64(card.design?.portrait, 107000),
      };
      if (route[2]?.toLowerCase() === 'hello') {
        return greetingView(card, links, route[1].toLowerCase(), request, head);
      }
      if (route[2]) {
        return new Response(head ? null : vcard(card, links), {
          headers: {
            ...headers, 'content-type': 'text/vcard; charset=utf-8',
            'content-disposition': 'attachment; filename="icard.vcf"',
          },
        });
      }
      const detail = [card.title, card.company].filter(Boolean).join(' · ');
      return page(`${card.name} · I-card`, detail || 'Danh thiếp điện tử',
        head ? '' : profileView(card, links, '/c/' + route[1], request, url.searchParams.get('app') === 'required'),
        200, head, links.email || links.zalo ? greetingScript : '');
    } catch {
      return page('Tạm thời chưa tải được', 'I-card',
        '<article class="welcome"><h1>Tạm thời chưa tải được</h1><p>Hãy mở lại liên kết sau ít phút.</p></article>', 503, head);
    }
  },
};
