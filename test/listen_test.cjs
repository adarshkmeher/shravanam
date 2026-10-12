const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const {lecturePath, intentUrl, storeUrl} = require('../public/listen.js');
const path = '/lectures/A & B + 50% # कृष्ण.mp3';
const query = '?' + new URLSearchParams({path});
test('preserves encoded lecture identity through intent and store fallback', () => {
  assert.equal(lecturePath(query), path);
  const intent = intentUrl(path);
  assert.equal(lecturePath(intent.split('?')[1].split('#Intent')[0]), path);
  assert.ok(intent.includes('package=com.shravanam.app;'));
  assert.ok(intent.includes('S.browser_fallback_url=' + encodeURIComponent(storeUrl)));
});
test('rejects malformed and ambiguous inputs', () => {
  for (const query of ['', '?path=/a.mp3&path=/b.mp3', '?path=//evil/a.mp3',
    '?path=/../a.mp3', '?path=/a%00.mp3', '?path=/a\\b.mp3', '?path=/a.html']) {
    assert.equal(lecturePath(query), null, query);
  }
});
function page(search, userAgent) {
  const elements = {open: {hidden: true}, message: {textContent: ''}};
  let destination;
  vm.runInNewContext(fs.readFileSync(require.resolve('../public/listen.js'), 'utf8'), {
    URLSearchParams, document: {getElementById: id => elements[id]}, navigator: {userAgent},
    window: {location: {search, replace: url => {destination = url;}}},
  });
  return {elements, destination};
}
test('Android web fallback redirects to the exact Play listing', () => {
  const result = page(query, 'Android');
  assert.equal(result.destination, storeUrl);
  assert.equal(result.elements.open.href, intentUrl(path));
});
test('desktop retains the app and store choices without redirect', () => {
  assert.equal(page(query, 'Linux').destination, undefined);
});
test('invalid links neither launch nor redirect', () => {
  const result = page('?path=bad', 'Android');
  assert.equal(result.destination, undefined);
  assert.equal(result.elements.open.hidden, true);
  assert.match(result.elements.message.textContent, /invalid/);
});
