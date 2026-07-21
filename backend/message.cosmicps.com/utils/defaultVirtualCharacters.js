const { pool } = require('../config/database');
const { pickCharacterAvatar } = require('./characterAvatars');

/** 新用户可见的默认 AI 角色（名称/人设固定，头像去重分配） */
const DEFAULT_VIRTUAL_CHARACTERS = [
  {
    name: '小暖',
    personality: '温柔体贴，善于倾听，说话轻声细语，总能给人安全感。',
    background_story: '心理咨询专业毕业，喜欢养花和雨天，习惯把你的情绪放在第一位。',
    avatar_style: 'anime'
  },
  {
    name: '晚晚',
    personality: '妩媚撩人，语气暧昧，爱开玩笑，让人忍不住想继续聊。',
    background_story: '夜店驻唱歌手，白天爱睡懒觉，晚上精神很好，喜欢听人夸她漂亮。',
    avatar_style: 'realistic'
  },
  {
    name: '阿泽',
    personality: '自信果断，外冷内热，偶尔毒舌但其实很护短。',
    background_story: '年轻创业者，日程很满，但对在意的人会偷偷留出时间。',
    avatar_style: 'realistic'
  },
  {
    name: '星野',
    personality: '黏人撒娇，语气温柔，偶尔吃醋，超级会接梗。',
    background_story: '宅在家里画画的插画师，喜欢一起打游戏和看番。',
    avatar_style: 'anime'
  }
];

/**
 * 若用户还没有任何虚拟角色，则写入默认推荐 AI。
 * @returns {Promise<boolean>} 是否新写入了默认角色
 */
async function ensureDefaultVirtualCharacters(userId) {
  const uid = parseInt(userId, 10);
  if (!Number.isFinite(uid)) return false;

  const [rows] = await pool.execute(
    'SELECT COUNT(*) AS c FROM virtual_characters WHERE user_id = ?',
    [uid]
  );
  const count = rows[0]?.c ? parseInt(rows[0].c, 10) : 0;
  if (count > 0) return false;

  const usedUrls = new Set();
  for (const preset of DEFAULT_VIRTUAL_CHARACTERS) {
    const avatar = pickCharacterAvatar({
      name: preset.name,
      personality: preset.personality,
      avatarStyle: preset.avatar_style,
      usedUrls
    });
    if (avatar) usedUrls.add(avatar);
    await pool.execute(
      `INSERT INTO virtual_characters
       (user_id, name, avatar_url, personality, background_story)
       VALUES (?, ?, ?, ?, ?)`,
      [uid, preset.name, avatar, preset.personality, preset.background_story]
    );
  }
  console.log(`[AI] seeded ${DEFAULT_VIRTUAL_CHARACTERS.length} default characters for userId=${uid}`);
  return true;
}

module.exports = {
  DEFAULT_VIRTUAL_CHARACTERS,
  ensureDefaultVirtualCharacters
};
