(() => {
  'use strict';
  if (window.top !== window || document.contentType !== 'text/html') return;
  const url = new URL(location.href);
  if (url.username || url.password || url.port) return;
  const host = url.hostname;
  const short = /^(www\.)?(b23\.tv|bili2233\.cn)$/.test(host);
  const content = /^(www\.|m\.|bangumi\.|miniapp\.)?bilibili\.com$/.test(host)
    && /^\/(?:(?:mobile|h5|v)\/)?(?:video|bangumi|opus|dynamic|read|audio|cheese|medialist|space|playlist|topic|topic-detail|note|videozone|list|festival|blackboard|match|game|comment|music|search)(?:\/|$)/i.test(url.pathname);
  const channel = /^(space|live|t|search|music)\.bilibili\.com$/.test(host);
  if (!(short || content || channel)) return;
  if (/\/(?:login|oauth|passport|pay|auth)(?:\/|$)/i.test(url.pathname)
      || /[?&#](access_key|token|code|access_token|auth_key|ticket)=/i.test(url.href)) return;

  const target = 'accessibilibili://open?url=' + encodeURIComponent(url.href);
  function offerLink() {
    if (!document.body || location.href !== url.href) return;
    const bar = document.createElement('aside');
    bar.style.cssText = 'position:fixed;top:0;left:0;z-index:2147483647;background:white;color:black;padding:12px;font:17px system-ui';
    const link = document.createElement('a');
    link.href = target;
    link.textContent = '用 Accessibilibili 開啟';
    link.style.color = '#00489e';
    const dismiss = document.createElement('button');
    dismiss.type = 'button';
    dismiss.textContent = '留在網頁';
    dismiss.style.cssText = 'margin-left:12px;min-height:44px;font:inherit';
    dismiss.addEventListener('click', () => bar.remove());
    bar.append(link, dismiss);
    document.body.prepend(bar);
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', offerLink, { once: true });
  } else {
    offerLink();
  }
  function openApp() {
    if (document.visibilityState !== 'visible' || location.href !== url.href) return;
    document.removeEventListener('visibilitychange', openApp);
    try { location.assign(target); } catch { /* The link remains available. */ }
  }
  if (document.visibilityState === 'visible') openApp();
  else document.addEventListener('visibilitychange', openApp);
})();
