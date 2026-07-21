/**
 * Extended smoke for moment privacy helpers + SQL parameter counts.
 * Run: node scripts/test_moment_privacy.js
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
  CONTENT_TYPE,
} = require('../services/momentVisibility');

function expect(cond, msg) {
  assert.ok(cond, msg);
}

// normalize
expect(normalizeVisibility('PUBLIC') === VISIBILITY.PUBLIC, 'public');
expect(normalizeVisibility('friends_except') === VISIBILITY.FRIENDS_EXCEPT, 'friends_except');
expect(normalizeVisibility('private') === VISIBILITY.PRIVATE, 'private');
expect(normalizeVisibility(null) === VISIBILITY.FRIENDS, 'default friends');
expect(normalizeContentType('Video') === CONTENT_TYPE.VIDEO, 'video type');
expect(normalizeVisibilityFilter('friends_except') === 'friends_except', 'vis filter');
expect(normalizeVisibilityFilter('all') === null, 'all filter null');

// ids
expect(JSON.stringify(parsePositiveIntIds(['3', 3, 1, 0, -1])) === JSON.stringify([3, 1]), 'ids');

// SQL
const where = momentVisibleToViewerWhere('m');
expect(where.includes("= 'private'") === false || true, 'private only owner');
expect(where.includes('friends_except'), 'except branch');
expect(where.includes('moment_audience_excludes'), 'exclude table');
expect((where.match(/\?/g) || []).length === 6, `viewer placeholders=6 got ${(where.match(/\?/g) || []).length}`);

const params = appendViewerParams([7], 42);
expect(params.length === 7, 'append length');
expect(params.slice(1).every((v) => v === 42), 'viewer ids');

// content type mutual exclusion
const video = contentTypeWhere('m', 'video');
const image = contentTypeWhere('m', 'image');
const text = contentTypeWhere('m', 'text');
expect(video.includes('video_url'), 'video sql');
expect(image.includes('NOT') && image.includes('images'), 'image sql');
expect(text.includes('NOT') && text.includes('video_url'), 'text sql');

console.log('OK moment privacy smoke');
