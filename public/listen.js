/* Also exported for dependency-free Node tests. No user data enters HTML. */
(function () {
  'use strict';
  const storeUrl = 'https://play.google.com/store/apps/details?id=com.shravanam.app';

  function lecturePath(search) {
    const paths = new URLSearchParams(search).getAll('path');
    if (paths.length !== 1) return null;
    const path = paths[0];
    if (!path.startsWith('/') || path.startsWith('//') ||
        /[\\\x00-\x1f]/.test(path) ||
        path.split('/').some(part => part === '.' || part === '..') ||
        !path.toLowerCase().endsWith('.mp3')) return null;
    return path;
  }

  function intentUrl(path) {
    const query = new URLSearchParams({path}).toString();
    return 'intent://listen?' + query +
      '#Intent;scheme=shravanam;package=com.shravanam.app;' +
      'S.browser_fallback_url=' + encodeURIComponent(storeUrl) + ';end';
  }

  if (typeof module !== 'undefined') module.exports = {lecturePath, intentUrl, storeUrl};
  if (typeof document === 'undefined') return;
  const path = lecturePath(window.location.search);
  if (!path) {
    document.getElementById('message').textContent =
      'This lecture link is incomplete or invalid. Ask the sender to share it again.';
    return;
  }
  const open = document.getElementById('open');
  open.href = intentUrl(path);
  open.hidden = false;
  if (/Android/i.test(navigator.userAgent)) {
    // Verified App Links bypass this page when installed. Browser arrivals go
    // to Play; retain a user-gesture app button for browsers blocking redirects.
    window.location.replace(storeUrl);
  }
}());
