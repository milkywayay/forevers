/**
 * Shared small helpers for routes / workers.
 */

const { pool } = require('../config/database');

function parseBool01(v) {
  if (v === undefined || v === null) return null;
  if (v === true || v === 1 || v === '1' || v === 'true') return 1;
  if (v === false || v === 0 || v === '0' || v === 'false') return 0;
  return null;
}

function escapeLike(q) {
  return String(q).replace(/[\\%_]/g, (ch) => '\\' + ch);
}

async function isSessionMuted(userId, sessionId) {
  if (!userId || !sessionId) return false;
  const [rows] = await pool.execute(
    `SELECT is_muted FROM session_preferences WHERE user_id = ? AND session_id = ? LIMIT 1`,
    [userId, sessionId]
  );
  return rows.length > 0 && Number(rows[0].is_muted) === 1;
}

module.exports = { parseBool01, escapeLike, isSessionMuted };
