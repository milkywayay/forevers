/**
 * Unit-style smoke for moment visibility helpers (no DB required).
 * Run: node scripts/test_moment_visibility.js
 */

const assert = require('assert');
const {
  normalizeVisibility,
  normalizeContentType,
  normalizeVisibilityFilter,
  parsePositiveIntIds,
  contentTypeWhere,
  momentVisibleToViewerWhere,
  appendViewerParams,
  VISIBILITY,
} = require('../services/momentVisibility');

assert.strictEqual(normalizeVisibility('public'), VISIBILITY.PUBLIC);
assert.strictEqual(normalizeVisibility('private'), VISIBILITY.PRIVATE);
assert.strictEqual(normalizeVisibility('friends_except'), VISIBILITY.FRIENDS_EXCEPT);
assert.strictEqual(normalizeVisibility('weird'), VISIBILITY.FRIENDS);

assert.strictEqual(normalizeContentType('video'), 'video');
assert.strictEqual(normalizeContentType('IMAGE'), 'image');
assert.strictEqual(normalizeContentType(''), 'all');

assert.strictEqual(normalizeVisibilityFilter('all'), null);
assert.strictEqual(normalizeVisibilityFilter('private'), 'private');
assert.strictEqual(normalizeVisibilityFilter('xyz'), null);

assert.deepStrictEqual(parsePositiveIntIds([1, '2', 2, 'x', 0, -3]), [1, 2]);
assert.deepStrictEqual(parsePositiveIntIds('1,2,2'), [1, 2]);

const sql = momentVisibleToViewerWhere('m');
assert.ok(sql.includes("= 'friends_except'"));
assert.ok(sql.includes('moment_audience_excludes'));
assert.ok(sql.includes('blocked'));

const params = appendViewerParams(['seed'], 99);
assert.deepStrictEqual(params, ['seed', 99, 99, 99, 99, 99, 99]);

assert.ok(contentTypeWhere('m', 'video').includes('video_url'));
assert.ok(contentTypeWhere('m', 'image').includes('images'));
assert.ok(contentTypeWhere('m', 'text').includes('NOT'));
assert.strictEqual(contentTypeWhere('m', 'all'), '1=1');

console.log('OK moment visibility helpers');
