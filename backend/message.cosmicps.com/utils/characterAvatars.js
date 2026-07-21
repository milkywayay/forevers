/**
 * 虚拟角色默认头像池：写实 + 动漫风格，按用户已占用 URL 去重分配。
 */

function rangeUrls(prefix, start, end) {
  const out = [];
  for (let i = start; i <= end; i += 1) {
    out.push(`${prefix}${i}.jpg`);
  }
  return out;
}

function dicebear(style, seeds) {
  return seeds.map(
    (seed) => `https://api.dicebear.com/9.x/${style}/png?seed=${encodeURIComponent(seed)}&size=256`
  );
}

const REALISTIC_FEMALE = rangeUrls('https://randomuser.me/api/portraits/women/', 0, 69);
const REALISTIC_MALE = rangeUrls('https://randomuser.me/api/portraits/men/', 0, 69);

const ANIME_FEMALE = [
  ...dicebear('lorelei', [
    'Aria', 'Luna', 'Mika', 'Yuki', 'Hana', 'Sora', 'Rin', 'Nana', 'Kai', 'Mei',
    'Coco', 'Lia', 'Eve', 'Iris', 'Noa', 'Rhea', 'Tina', 'Uma', 'Vera', 'Wren',
    'Yuna', 'Zara', 'Aiko', 'Bella', 'Chloe', 'Dora', 'Elena', 'Faye', 'Gina', 'Hilda'
  ]),
  ...dicebear('notionists', [
    'Sakura', 'Momo', 'Kira', 'Nami', 'Pika', 'Riko', 'Suki', 'Tomo', 'Ume', 'Vivi'
  ])
];

const ANIME_MALE = [
  ...dicebear('adventurer', [
    'Hiro', 'Ken', 'Leo', 'Max', 'Neo', 'Owen', 'Paul', 'Quin', 'Ray', 'Sam',
    'Tao', 'Ugo', 'Vic', 'Will', 'Xander', 'Yuri', 'Zack', 'Ace', 'Ben', 'Cy'
  ]),
  ...dicebear('notionists', [
    'Akira', 'Blake', 'Cain', 'Drew', 'Erik', 'Finn', 'Gabe', 'Hank', 'Ivan', 'Jade'
  ])
];

function looksFemale(name = '', personality = '') {
  const text = `${name} ${personality}`.toLowerCase();
  if (/男|少侠|公子|先生|哥哥|总裁|学长|boyfriend|boy|man|male|him\b/.test(text)) {
    return false;
  }
  if (/女|姐|妹|美|柔|萝|御|妃|娘|女神|女友|小姐|sexy|girl|woman|lady|her\b|美女|女神/.test(text)) {
    return true;
  }
  // 默认偏女性向（产品以陪伴聊天为主）
  return true;
}

function pickFromPool(pool, usedSet) {
  const available = pool.filter((url) => !usedSet.has(url));
  const source = available.length > 0 ? available : pool;
  if (source.length === 0) return null;
  const idx = Math.floor(Math.random() * source.length);
  return source[idx];
}

/**
 * @param {{ name?: string, personality?: string, avatarStyle?: string, usedUrls?: Iterable<string> }} opts
 * @returns {string|null}
 */
function pickCharacterAvatar(opts = {}) {
  const name = opts.name || '';
  const personality = opts.personality || '';
  const style = String(opts.avatarStyle || 'auto').toLowerCase();
  const usedSet = new Set(
    Array.from(opts.usedUrls || []).filter((u) => typeof u === 'string' && u.trim())
  );
  const female = looksFemale(name, personality);

  let pool;
  if (style === 'realistic' || style === 'real' || style === 'photo') {
    pool = female ? REALISTIC_FEMALE : REALISTIC_MALE;
  } else if (style === 'anime' || style === 'cartoon' || style === 'illustration') {
    pool = female ? ANIME_FEMALE : ANIME_MALE;
  } else {
    // auto：写实与动漫混抽，增加多样性
    pool = female
      ? [...REALISTIC_FEMALE, ...ANIME_FEMALE]
      : [...REALISTIC_MALE, ...ANIME_MALE];
  }

  return pickFromPool(pool, usedSet);
}

module.exports = {
  pickCharacterAvatar,
  looksFemale
};
