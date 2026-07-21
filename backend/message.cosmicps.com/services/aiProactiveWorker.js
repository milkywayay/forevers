/**
 * AI 主动问候：每 15 分钟扫描一次，按中国时区早晚窗口发送短问候。
 */
const { pool } = require('../config/database');
const { emitToUser } = require('./realtime');
const { sendMessagePush } = require('./push');

const INTERVAL_MS = 15 * 60 * 1000;

const MORNING_GREETINGS = [
  '早上好呀～新的一天开始了，记得吃早餐哦！',
  '早安！今天天气怎么样？希望你心情不错～',
  '嗨，早上好！昨晚睡得好吗？',
];

const EVENING_GREETINGS = [
  '晚上好～今天辛苦了，好好休息吧。',
  '夜深了，记得早点睡哦～',
  '晚上好呀，今天过得怎么样？',
];

function chinaHourNow() {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Shanghai',
    hour: 'numeric',
    hour12: false,
  }).formatToParts(new Date());
  const hour = parseInt(parts.find((p) => p.type === 'hour')?.value || '0', 10);
  return Number.isFinite(hour) ? hour : 0;
}

function chinaDateKey() {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Shanghai',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date());
}

function chinaTodayStart() {
  const key = chinaDateKey(); // YYYY-MM-DD in Asia/Shanghai
  return new Date(`${key}T00:00:00+08:00`);
}

function pickGreeting(isMorning) {
  const list = isMorning ? MORNING_GREETINGS : EVENING_GREETINGS;
  return list[Math.floor(Math.random() * list.length)];
}

async function processProactiveGreetings() {
  const hour = chinaHourNow();
  const isMorning = hour >= 7 && hour < 9;
  const isEvening = hour >= 21 && hour < 23;
  if (!isMorning && !isEvening) return;

  const dayStart = chinaTodayStart();

  const [rows] = await pool.execute(
    `SELECT ps.user_id, ps.character_id, ps.morning_enabled, ps.evening_enabled, ps.last_sent_at,
            vc.name as character_name, vc.avatar_url as character_avatar
     FROM ai_proactive_settings ps
     JOIN virtual_characters vc ON vc.id = ps.character_id AND vc.user_id = ps.user_id
     WHERE ps.enabled = 1`
  );

  for (const row of rows) {
    try {
      if (isMorning && !Number(row.morning_enabled)) continue;
      if (isEvening && !Number(row.evening_enabled)) continue;

      // 原子占坑：同一天仅一人/进程能 claim 成功
      const [claimResult] = await pool.execute(
        `UPDATE ai_proactive_settings SET last_sent_at = NOW()
         WHERE user_id = ? AND character_id = ? AND enabled = 1
         AND (last_sent_at IS NULL OR last_sent_at < ?)`,
        [row.user_id, row.character_id, dayStart]
      );
      if (!claimResult || claimResult.affectedRows !== 1) continue;

      const [sessions] = await pool.execute(
        `SELECT id FROM chat_sessions
         WHERE user_id = ? AND chat_type = 'virtual' AND virtual_character_id = ?
         ORDER BY last_message_at DESC, id DESC
         LIMIT 1`,
        [row.user_id, row.character_id]
      );
      if (!sessions.length) continue;
      const sessionId = sessions[0].id;
      const content = pickGreeting(isMorning);

      const [insertResult] = await pool.execute(
        `INSERT INTO messages
         (session_id, sender_id, receiver_id, content, message_type, is_ai_generated)
         VALUES (?, ?, NULL, ?, 'text', TRUE)`,
        [sessionId, row.user_id, content]
      );

      await pool.execute(
        'UPDATE chat_sessions SET last_message_at = NOW() WHERE id = ?',
        [sessionId]
      );

      const messageId = insertResult.insertId;
      const socketMessage = {
        id: messageId,
        session_id: sessionId,
        sender_id: row.user_id,
        receiver_id: null,
        content,
        message_type: 'text',
        is_ai_generated: true,
        sender_nickname: row.character_name || 'AI',
        sender_avatar: row.character_avatar || null,
        created_at: new Date().toISOString(),
      };
      emitToUser(row.user_id, 'new_message', socketMessage);

      try {
        const [[urow]] = await pool.execute(
          'SELECT apns_device_token, apns_env, apns_bundle_id FROM users WHERE id = ?',
          [row.user_id]
        );
        if (urow?.apns_device_token) {
          await sendMessagePush(urow.apns_device_token, {
            title: row.character_name || 'AI',
            body: content,
            sessionId,
            senderId: row.user_id,
            messageId,
            senderAvatar: row.character_avatar || null,
            senderName: row.character_name || 'AI',
            apnsEnv: urow.apns_env,
            bundleId: urow.apns_bundle_id,
          });
        }
      } catch (pushErr) {
        console.warn('[AI Proactive] push failed:', pushErr.message);
      }
    } catch (e) {
      console.warn('[AI Proactive] row failed:', e.message);
    }
  }
}

function startAiProactiveWorker() {
  console.log('🤖 AI 主动问候 worker 已启动（每 15 分钟）');
  const tick = () => {
    processProactiveGreetings().catch((e) => {
      console.warn('[AI Proactive] tick error:', e.message);
    });
  };
  // 启动后稍延迟再跑，避免与 DB init 抢连接
  setTimeout(tick, 20_000);
  setInterval(tick, INTERVAL_MS);
}

module.exports = { startAiProactiveWorker, processProactiveGreetings };
