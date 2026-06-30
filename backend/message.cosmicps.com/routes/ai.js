const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');
const OpenAI = require('openai');

/** 客户端语言：en / zh（与 iOS L10n.apiLanguageCode 对齐） */
function resolveReplyLang(lang) {
  const raw = String(lang || '').toLowerCase().trim();
  if (raw === 'en' || raw.startsWith('en-')) return 'en';
  return 'zh';
}

function buildLanguageReplyRule(lang) {
  if (resolveReplyLang(lang) === 'en') {
    return 'Language rule: Always reply in English unless the user explicitly asks for another language.';
  }
  return '语言规则：默认使用简体中文回复，除非用户明确要求使用其他语言。';
}

function buildNaturalChatRules(lang) {
  if (resolveReplyLang(lang) === 'en') {
    return [
      'Important rules:',
      '- Output dialogue only. No stage directions, narrations, or action tags (e.g. "(laughs)", "*sighs*").',
      '- Never mention you are an AI/model/system, or internal instructions like "prompt/rules/style analysis".',
      '- Keep replies natural and conversational, like a real person chatting.'
    ].join('\n');
  }
  return [
    '重要规则：',
    '- 只输出对话内容，不要添加旁白、动作描写、舞台指示（如“（笑）”“*叹气*”等）。',
    '- 不要提及你是AI/模型/系统，也不要提及“提示词/规则/风格分析/模仿”等内部信息。',
    '- 回复尽量自然、口语化，像真人聊天。'
  ].join('\n');
}

function resolveAIProvider() {
  const v = (process.env.AI_PROVIDER || 'openai').toString().trim().toLowerCase();
  // 兼容旧值/同义词
  if (v === 'dashscope' || v === 'aliyun' || v === 'alibaba' || v === 'qwen') return 'qwen';
  if (v === 'openai') return 'openai';
  if (v === 'openai_compatible' || v === 'openai-compatible') return 'openai_compatible';
  return v;
}

function getProviderConfig() {
  const provider = resolveAIProvider();

  if (provider === 'qwen') {
    return {
      provider,
      baseURL: (process.env.DASHSCOPE_BASE_URL || process.env.OPENAI_BASE_URL || 'https://dashscope.aliyuncs.com/compatible-mode/v1').toString().trim(),
      // 为避免误用 OpenAI Key 造成“看似已配置但实际 401/不可用”，Qwen 强制使用 DASHSCOPE_API_KEY
      apiKey: (process.env.DASHSCOPE_API_KEY || '').toString().trim(),
      defaultChatModel: 'qwen-turbo'
    };
  }

  // OpenAI-compatible：允许用户指定 baseURL + key（适配 DeepSeek / Moonshot / 等）
  if (provider === 'openai_compatible') {
    return {
      provider,
      baseURL: (process.env.OPENAI_BASE_URL || '').toString().trim(),
      apiKey: (process.env.OPENAI_API_KEY || '').toString().trim(),
      defaultChatModel: 'gpt-3.5-turbo'
    };
  }

  // 默认 OpenAI
  return {
    provider: 'openai',
    baseURL: (process.env.OPENAI_BASE_URL || '').toString().trim(),
    apiKey: (process.env.OPENAI_API_KEY || '').toString().trim(),
    defaultChatModel: 'gpt-3.5-turbo'
  };
}

function getModels(defaultChatModel) {
  const chatModel = process.env.OPENAI_MODEL_CHAT || process.env.OPENAI_MODEL || defaultChatModel;
  const analysisModel = process.env.OPENAI_MODEL_ANALYSIS || process.env.OPENAI_MODEL || chatModel;
  return { chatModel, analysisModel };
}

function createLLMClient() {
  const cfg = getProviderConfig();
  if (!cfg.apiKey) {
    const hint = cfg.provider === 'qwen'
      ? '缺少 DASHSCOPE_API_KEY'
      : '缺少 OPENAI_API_KEY';
    const err = new Error(`[AI] LLM 配置错误：${hint}`);
    err.code = 'AI_CONFIG_MISSING_KEY';
    throw err;
  }

  // OpenAI SDK 支持 baseURL（用于 OpenAI-compatible / DashScope compatible-mode）
  const opts = { apiKey: cfg.apiKey };
  if (cfg.baseURL) opts.baseURL = cfg.baseURL;
  return { client: new OpenAI(opts), cfg };
}

// AI 配置诊断（不回传任何密钥内容）
router.get('/config-check', authenticate, (req, res) => {
  const cfg = getProviderConfig();
  const { chatModel, analysisModel } = getModels(cfg.defaultChatModel);
  res.json({
    provider: cfg.provider,
    base_url: cfg.baseURL || null,
    chat_model: chatModel,
    analysis_model: analysisModel,
    key_set: Boolean(cfg.apiKey)
  });
});

// 创建虚拟角色
router.post('/virtual-characters', authenticate, async (req, res) => {
  try {
    const { name, avatar_url, personality, background_story } = req.body;

    if (!name) {
      return res.status(400).json({ error: '角色名称不能为空' });
    }

    const [result] = await pool.execute(
      `INSERT INTO virtual_characters 
       (user_id, name, avatar_url, personality, background_story) 
       VALUES (?, ?, ?, ?, ?)`,
      [req.user.id, name, avatar_url || null, personality || null, background_story || null]
    );

    const [characters] = await pool.execute(
      'SELECT * FROM virtual_characters WHERE id = ?',
      [result.insertId]
    );

    res.status(201).json({ character: characters[0] });
  } catch (error) {
    console.error('创建虚拟角色错误:', error);
    res.status(500).json({ error: '创建虚拟角色失败' });
  }
});

// 获取用户的虚拟角色列表
router.get('/virtual-characters', authenticate, async (req, res) => {
  try {
    const [characters] = await pool.execute(
      'SELECT * FROM virtual_characters WHERE user_id = ? ORDER BY created_at DESC',
      [req.user.id]
    );

    res.json({ characters });
  } catch (error) {
    console.error('获取虚拟角色列表错误:', error);
    res.status(500).json({ error: '获取虚拟角色列表失败' });
  }
});

// 更新虚拟角色
router.put('/virtual-characters/:characterId', authenticate, async (req, res) => {
  try {
    const { characterId } = req.params;
    const { name, avatar_url, personality, background_story } = req.body;

    // 验证角色属于当前用户
    const [characters] = await pool.execute(
      'SELECT id FROM virtual_characters WHERE id = ? AND user_id = ?',
      [characterId, req.user.id]
    );

    if (characters.length === 0) {
      return res.status(404).json({ error: '虚拟角色不存在' });
    }

    const updates = {};
    const values = [];

    if (name !== undefined) {
      updates.name = name;
      values.push(name);
    }
    if (avatar_url !== undefined) {
      updates.avatar_url = avatar_url;
      values.push(avatar_url);
    }
    if (personality !== undefined) {
      updates.personality = personality;
      values.push(personality);
    }
    if (background_story !== undefined) {
      updates.background_story = background_story;
      values.push(background_story);
    }

    if (values.length === 0) {
      return res.status(400).json({ error: '没有要更新的字段' });
    }

    const setClause = Object.keys(updates).map(key => `${key} = ?`).join(', ');
    values.push(characterId);

    await pool.execute(
      `UPDATE virtual_characters SET ${setClause} WHERE id = ?`,
      values
    );

    const [updated] = await pool.execute(
      'SELECT * FROM virtual_characters WHERE id = ?',
      [characterId]
    );

    res.json({ character: updated[0] });
  } catch (error) {
    console.error('更新虚拟角色错误:', error);
    res.status(500).json({ error: '更新虚拟角色失败' });
  }
});

// 删除虚拟角色（同时删除关联的虚拟聊天会话）
router.delete('/virtual-characters/:characterId', authenticate, async (req, res) => {
  try {
    const characterId = parseInt(req.params.characterId, 10);
    if (!characterId || Number.isNaN(characterId)) {
      return res.status(400).json({ error: '无效的角色 ID' });
    }

    const [owned] = await pool.execute(
      'SELECT id FROM virtual_characters WHERE id = ? AND user_id = ?',
      [characterId, req.user.id]
    );
    if (owned.length === 0) {
      return res.status(404).json({ error: '虚拟角色不存在' });
    }

    // 先删关联会话（messages 随 session 级联删除）
    await pool.execute(
      `DELETE FROM chat_sessions
       WHERE user_id = ? AND chat_type = 'virtual' AND virtual_character_id = ?`,
      [req.user.id, characterId]
    );

    const [result] = await pool.execute(
      'DELETE FROM virtual_characters WHERE id = ? AND user_id = ?',
      [characterId, req.user.id]
    );

    if (result.affectedRows === 0) {
      return res.status(404).json({ error: '虚拟角色不存在' });
    }

    res.json({ message: '虚拟角色已删除' });
  } catch (error) {
    console.error('删除虚拟角色错误:', error);
    res.status(500).json({ error: '删除虚拟角色失败' });
  }
});

// AI 计费状态（给前端展示）
router.get('/billing-status', authenticate, async (req, res) => {
  try {
    // 注意：允许设置为 0（0 是合法值），不能用 `|| 30` 回退
    const parsed = parseInt(String(process.env.AI_FREE_MESSAGES_PER_DAY ?? ''), 10);
    const freeLimit = Number.isFinite(parsed) ? Math.max(0, parsed) : 30;
    const priceCny = parseFloat(process.env.AI_PRICE_CNY || '9.9');

    let credits = 0;
    let used = 0;
    try {
      const [rows] = await pool.execute('SELECT credits FROM user_ai_credits WHERE user_id = ?', [req.user.id]);
      credits = rows[0]?.credits ? parseInt(rows[0].credits, 10) : 0;
    } catch (_) {}
    try {
      const [urows] = await pool.execute('SELECT used FROM ai_usage_daily WHERE user_id = ? AND day = CURDATE()', [req.user.id]);
      used = urows[0]?.used ? parseInt(urows[0].used, 10) : 0;
    } catch (_) {}

    res.json({ free_limit: freeLimit, used, credits, price_cny: priceCny });
  } catch (e) {
    res.status(500).json({ error: '获取计费状态失败' });
  }
});

// 测试/运营：增加 credits（可用来“付费解锁”）
router.post('/credits/add', authenticate, async (req, res) => {
  try {
    if (String(process.env.ALLOW_AI_CREDITS_TOPUP || 'false').toLowerCase() !== 'true') {
      return res.status(403).json({ error: '未开放充值接口' });
    }

    const amount = parseInt(req.body?.amount, 10);
    if (!amount || amount <= 0) return res.status(400).json({ error: '无效的 amount' });

    await pool.execute(
      `INSERT INTO user_ai_credits (user_id, credits)
       VALUES (?, ?)
       ON DUPLICATE KEY UPDATE credits = credits + VALUES(credits)`,
      [req.user.id, amount]
    );

    const [rows] = await pool.execute('SELECT credits FROM user_ai_credits WHERE user_id = ?', [req.user.id]);
    res.json({ message: 'OK', credits: rows[0]?.credits || 0 });
  } catch (e) {
    console.error('[AI] credits/add error:', e);
    res.status(500).json({ error: '充值失败' });
  }
});

// AI生成回复（用于AI续聊和虚拟角色聊天）
router.post('/generate-reply', authenticate, async (req, res) => {
  // 记录本次扣费类型，便于在生成失败时退还，避免"白扣"
  let aiCharge = { type: null };
  const refundAICharge = async () => {
    try {
      if (aiCharge.type === 'credit') {
        await pool.execute('UPDATE user_ai_credits SET credits = credits + 1 WHERE user_id = ?', [req.user.id]);
      } else if (aiCharge.type === 'free') {
        await pool.execute(
          'UPDATE ai_usage_daily SET used = GREATEST(used - 1, 0) WHERE user_id = ? AND day = CURDATE()',
          [req.user.id]
        );
      }
    } catch (e) {
      console.warn('[AI] 退还扣费失败:', e.message);
    } finally {
      aiCharge.type = null;
    }
  };
  try {
    const { session_id, message, reply_to_message_id, lang } = req.body;
    const replyLang = resolveReplyLang(lang);

    if (!session_id || !message) {
      return res.status(400).json({ error: '会话ID和消息内容不能为空' });
    }

    const { client: openai, cfg } = createLLMClient();
    const { chatModel: CHAT_MODEL, analysisModel: ANALYSIS_MODEL } = getModels(cfg.defaultChatModel);

    // 幂等：如果客户端带了 reply_to_message_id，优先返回“已生成过”的那条 AI 回复，避免网络断开后重复生成
    const replyToId = reply_to_message_id ? parseInt(reply_to_message_id, 10) : null;
    if (replyToId) {
      const [existingAi] = await pool.execute(
        `SELECT 
           m.*,
           u.nickname as sender_nickname,
           u.avatar_url as sender_avatar,
           rm.content as reply_to_content,
           ru.nickname as reply_to_sender_name
         FROM messages m
         LEFT JOIN users u ON m.sender_id = u.id
         LEFT JOIN messages rm ON m.reply_to_message_id = rm.id
         LEFT JOIN users ru ON rm.sender_id = ru.id
         WHERE m.session_id = ? AND m.reply_to_message_id = ? AND m.is_ai_generated = TRUE
         ORDER BY m.created_at DESC
         LIMIT 1`,
        [session_id, replyToId]
      );
      if (existingAi.length > 0) {
        let out = existingAi[0];
        out.is_ai_generated = Boolean(out.is_ai_generated);
        out.is_recalled = Boolean(out.is_recalled);
        if (out.sender_avatar && out.sender_avatar.startsWith('/')) {
          const protocol = req.protocol;
          const host = req.get('host');
          out.sender_avatar = `${protocol}://${host}${out.sender_avatar}`;
        }
        return res.json({ message: out, receiver_session_id: null });
      }
    }

    // 获取会话信息
    const [sessions] = await pool.execute(`
      SELECT cs.*, vc.name as character_name, vc.avatar_url as character_avatar, vc.personality, vc.background_story
      FROM chat_sessions cs
      LEFT JOIN virtual_characters vc ON cs.virtual_character_id = vc.id
      WHERE cs.id = ? AND cs.user_id = ?
    `, [session_id, req.user.id]);

    if (sessions.length === 0) {
      return res.status(404).json({ error: '会话不存在' });
    }

    const session = sessions[0];
    let realSessionIdForContext = null;
    let aiContinueTargetUserId = null;

    // AI 计费/配额（可选）
    // - 每次生成回复消耗 1 次（仅在未命中幂等缓存时）
    // - 优先消耗 credits（user_ai_credits）
    // - 否则消耗当日免费额度（ai_usage_daily + AI_FREE_MESSAGES_PER_DAY）
    if (session.chat_type === 'virtual' || session.chat_type === 'ai_continue') {
      // 注意：允许设置为 0（0 是合法值），不能用 `|| 30` 回退
      const parsed = parseInt(String(process.env.AI_FREE_MESSAGES_PER_DAY ?? ''), 10);
      const freeLimit = Number.isFinite(parsed) ? Math.max(0, parsed) : 30;
      const priceCny = parseFloat(process.env.AI_PRICE_CNY || '9.9');

      // 优先扣 credits（原子：仅当 credits>=1 才扣减，防并发超扣）。DB 异常不再静默吞，交由外层 catch 返回 500
      const [creditUpd] = await pool.execute(
        'UPDATE user_ai_credits SET credits = credits - 1 WHERE user_id = ? AND credits >= 1',
        [req.user.id]
      );

      if (creditUpd.affectedRows > 0) {
        aiCharge = { type: 'credit' };
      } else if (freeLimit > 0) {
        // 原子递增当日免费额度：达上限则不递增。affectedRows: 1=新建, 2=+1成功, 0=已达上限未变
        const [usageUpd] = await pool.execute(
          `INSERT INTO ai_usage_daily (user_id, day, used)
           VALUES (?, CURDATE(), 1)
           ON DUPLICATE KEY UPDATE used = IF(used < ?, used + 1, used)`,
          [req.user.id, freeLimit]
        );
        if (usageUpd.affectedRows === 0) {
          const [urows] = await pool.execute(
            'SELECT used FROM ai_usage_daily WHERE user_id = ? AND day = CURDATE()',
            [req.user.id]
          );
          const used = urows[0]?.used ? parseInt(urows[0].used, 10) : freeLimit;
          return res.status(402).json({
            error: '聊天次数已达到上限，请先付费后继续',
            code: 'AI_PAYMENT_REQUIRED',
            free_limit: freeLimit,
            used,
            credits: 0,
            price_cny: priceCny
          });
        }
        aiCharge = { type: 'free' };
      } else {
        return res.status(402).json({
          error: '请先付费后继续',
          code: 'AI_PAYMENT_REQUIRED',
          free_limit: 0,
          used: 0,
          credits: 0,
          price_cny: priceCny
        });
      }
    }

    // 获取当前 AI 会话历史（用于上下文）
    const [sessionMessages] = await pool.execute(`
      SELECT m.content, m.is_ai_generated, u.nickname as sender_name, u.id as sender_id
      FROM messages m
      LEFT JOIN users u ON m.sender_id = u.id
      WHERE m.session_id = ?
      ORDER BY m.created_at DESC
      LIMIT 50
    `, [session_id]);

    // 构建提示词
    let systemPrompt = replyLang === 'en'
      ? 'You are a friendly chat companion.'
      : '你是一个友好的聊天助手。';

    if (session.chat_type === 'virtual' && session.character_name) {
      systemPrompt = replyLang === 'en'
        ? `You are ${session.character_name}.`
        : `你是${session.character_name}。`;
      if (session.personality) {
        systemPrompt += replyLang === 'en'
          ? ` Your personality: ${session.personality}.`
          : `你的性格特点：${session.personality}。`;
      }
      if (session.background_story) {
        systemPrompt += replyLang === 'en'
          ? ` Your background: ${session.background_story}.`
          : `你的背景故事：${session.background_story}。`;
      }
      // 轻量记忆：提取用户近期发言，让角色记住说过的事
      const userMemories = sessionMessages
        .filter((m) => !m.is_ai_generated && m.content && m.content !== '[语音]' && m.content !== '[媒体]')
        .slice(0, 8)
        .map((m) => m.content.trim())
        .filter(Boolean);
      if (userMemories.length > 0) {
        const memoryText = userMemories.join(replyLang === 'en' ? '; ' : '；').slice(0, 600);
        systemPrompt += replyLang === 'en'
          ? `\nYou remember the user recently said: ${memoryText}. Reflect these naturally in your reply without listing them one by one.`
          : `\n你记得用户最近说过：${memoryText}。请在回复中自然体现这些记忆，不要逐条复述。`;
      }
    } else if (session.chat_type === 'ai_continue') {
      // AI续聊：从「真实聊天会话」中提取对方风格（而不是从 AI 会话中提取）
      const targetUserId = session.target_user_id;
      aiContinueTargetUserId = targetUserId || null;

      if (!targetUserId) {
        systemPrompt = replyLang === 'en'
          ? 'Reply naturally based on the chat history.'
          : '请根据聊天历史，以自然的语气回复。';
      } else {
        // 找到当前用户与目标用户的真实聊天会话（当前用户视角）
        const [realSessions] = await pool.execute(
          `SELECT id FROM chat_sessions
           WHERE user_id = ? AND chat_type = 'real' AND target_user_id = ?
           ORDER BY last_message_at DESC, updated_at DESC
           LIMIT 1`,
          [req.user.id, targetUserId]
        );

        let styleAnalysis = null;
        let cacheHit = false;
        if (realSessions.length > 0) {
          const realSessionId = realSessions[0].id;
          realSessionIdForContext = realSessionId;

          // 先尝试从 user_chat_styles 缓存读取
          const [cached] = await pool.execute(
            `SELECT style_analysis FROM user_chat_styles
             WHERE user_id = ? AND analyzed_by_user_id = ? AND session_id = ?
             LIMIT 1`,
            [targetUserId, req.user.id, realSessionId]
          );
          if (cached.length > 0 && cached[0].style_analysis) {
            styleAnalysis = cached[0].style_analysis;
            cacheHit = true;
          } else {
            // 拉取真实聊天中「对方」的历史消息来做风格分析
            const [realMsgs] = await pool.execute(
              `SELECT content FROM messages
               WHERE session_id = ? AND sender_id = ? AND (is_ai_generated IS NULL OR is_ai_generated = FALSE)
               ORDER BY created_at DESC
               LIMIT 80`,
              [realSessionId, targetUserId]
            );
            const otherUserMessages = realMsgs.map(m => m.content).filter(Boolean).join('\n');

            if (otherUserMessages.trim().length > 0) {
              const analysisPrompt = `分析以下聊天记录，总结说话者的特征：
1. 说话语气（正式/随意/可爱/严肃等）
2. 常用词汇和表达习惯
3. 情感倾向（积极/消极/中性）
4. 可能的年龄、性别、职业等特征

聊天记录：
${otherUserMessages.substring(0, 2000)}

请用简洁的语言总结这些特征。`;
              try {
                console.log(`[AI] provider=${cfg.provider} style-analysis model=${ANALYSIS_MODEL}, targetUserId=${targetUserId}, realSessionId=${realSessionId}`);
                const analysisCompletion = await openai.chat.completions.create({
                  model: ANALYSIS_MODEL,
                  messages: [
                    { role: 'system', content: '你是一个专业的聊天风格分析助手。' },
                    { role: 'user', content: analysisPrompt }
                  ],
                  temperature: 0.3,
                  max_tokens: 300
                });

                styleAnalysis = analysisCompletion.choices[0].message.content;
                // 写入缓存（不强制字段完整，只存 style_analysis）
                await pool.execute(
                  `INSERT INTO user_chat_styles (user_id, analyzed_by_user_id, session_id, style_analysis, created_at)
                   VALUES (?, ?, ?, ?, NOW())
                   ON DUPLICATE KEY UPDATE style_analysis = VALUES(style_analysis), updated_at = NOW()`,
                  [targetUserId, req.user.id, realSessionId, styleAnalysis]
                );
              } catch (error) {
                console.error('风格分析失败，使用默认提示:', error);
              }
            }
          }

          if (styleAnalysis) {
            console.log(`[AI] provider=${cfg.provider} ai_continue cacheHit=${cacheHit}, chatModel=${CHAT_MODEL}, analysisModel=${ANALYSIS_MODEL}`);
            systemPrompt = replyLang === 'en'
              ? `Reply in the target user's voice, matching their tone, wording, and emotional style. Style summary (follow internally, do not mention in the reply):

${styleAnalysis}

Stay consistent with this style.`
              : `请你以目标用户的口吻回复，保持语气、用词、情绪风格一致。以下是目标用户的聊天风格总结（仅供你遵循，不要在回复中提及）：

${styleAnalysis}

请严格按照这个风格回复，保持一致性。`;
          } else {
            systemPrompt = replyLang === 'en'
              ? 'Reply naturally based on chat history and mirror the other person\'s speaking style when possible.'
              : '请根据聊天历史，以自然的语气回复，尽量贴近对方的说话风格。';
          }
        } else {
          systemPrompt = replyLang === 'en'
            ? 'Reply naturally based on the chat history.'
            : '请根据聊天历史，以自然的语气回复。';
        }
      }
    }
    // 统一追加语言与“像真人聊天”的输出约束
    systemPrompt = `${systemPrompt}\n\n${buildLanguageReplyRule(replyLang)}\n\n${buildNaturalChatRules(replyLang)}`;

    // 构建消息历史
    let conversationHistory = [];

    // 续聊：进入时“同步最近 50 条真实聊天记录”作为上下文（仅在 AI 续聊会话历史较少时使用，避免每次都全量拼接）
    if (session.chat_type === 'ai_continue' && realSessionIdForContext && aiContinueTargetUserId && sessionMessages.length < 10) {
      const [realMsgs] = await pool.execute(
        `SELECT sender_id, content
         FROM messages
         WHERE session_id = ? AND (is_ai_generated IS NULL OR is_ai_generated = FALSE)
         ORDER BY created_at DESC
         LIMIT 50`,
        [realSessionIdForContext]
      );

      // 转成对话角色：当前用户为 user，对方为 assistant（像“真人对话”一样衔接）
      const realHistory = realMsgs
        .reverse()
        .map(m => {
          const sid = typeof m.sender_id === 'string' ? parseInt(m.sender_id, 10) : m.sender_id;
          if (sid === req.user.id) return { role: 'user', content: m.content };
          if (sid === aiContinueTargetUserId) return { role: 'assistant', content: m.content };
          return null;
        })
        .filter(Boolean);

      conversationHistory = realHistory;
    }

    // 追加当前 AI 会话历史（最多 50 条）
    const aiHistory = sessionMessages.reverse().map(msg => ({
      role: msg.is_ai_generated ? 'assistant' : 'user',
      content: msg.content
    }));
    conversationHistory = [...conversationHistory, ...aiHistory];

    // 添加当前消息
    conversationHistory.push({
      role: 'user',
      content: message
    });

    // 调用OpenAI API
    console.log(`[AI] provider=${cfg.provider} generate-reply model=${CHAT_MODEL} session=${session_id} replyTo=${replyToId || ''} lang=${replyLang}`);
    const completion = await openai.chat.completions.create({
      model: CHAT_MODEL,
      messages: [
        { role: 'system', content: systemPrompt },
        ...conversationHistory
      ],
      temperature: 0.7,
      max_tokens: 500
    });

    const aiReply = completion?.choices?.[0]?.message?.content;
    if (!aiReply || !String(aiReply).trim()) {
      await refundAICharge();
      return res.status(502).json({ error: 'AI 未返回有效内容，请重试', code: 'AI_EMPTY_REPLY' });
    }

    // 保存AI回复到数据库
    const [result] = await pool.execute(
      `INSERT INTO messages 
       (session_id, sender_id, receiver_id, content, message_type, is_ai_generated, reply_to_message_id) 
       VALUES (?, ?, NULL, ?, 'text', TRUE, ?)`,
      [session_id, req.user.id, aiReply, replyToId]
    );

    // AI 回复已成功入库，本次扣费已结算（后续步骤失败不再退费）
    aiCharge = { type: null };

    // 更新会话最后消息时间
    await pool.execute(
      'UPDATE chat_sessions SET last_message_at = NOW() WHERE id = ?',
      [session_id]
    );

    // 返回完整消息结构（与 iOS 的 MessageResponse 解码一致）
    const [rows] = await pool.execute(`
      SELECT 
        m.*,
        u.nickname as sender_nickname,
        u.avatar_url as sender_avatar,
        rm.content as reply_to_content,
        ru.nickname as reply_to_sender_name
      FROM messages m
      LEFT JOIN users u ON m.sender_id = u.id
      LEFT JOIN messages rm ON m.reply_to_message_id = rm.id
      LEFT JOIN users ru ON rm.sender_id = ru.id
      WHERE m.id = ?
    `, [result.insertId]);

    let outMsg = rows[0];
    if (outMsg) {
      outMsg.is_ai_generated = Boolean(outMsg.is_ai_generated);
      outMsg.is_recalled = Boolean(outMsg.is_recalled);
      if (outMsg.sender_avatar && outMsg.sender_avatar.startsWith('/')) {
        const protocol = req.protocol;
        const host = req.get('host');
        outMsg.sender_avatar = `${protocol}://${host}${outMsg.sender_avatar}`;
      }
      // 虚拟角色会话：让前端更容易展示“AI身份”（可选字段覆盖）
      if (session.chat_type === 'virtual' && session.character_name) {
        outMsg.sender_nickname = session.character_name;
        if (session.character_avatar) {
          // 将虚拟角色头像规范为完整 URL
          if (typeof session.character_avatar === 'string' && session.character_avatar.startsWith('/')) {
            const protocol = req.protocol;
            const host = req.get('host');
            outMsg.sender_avatar = `${protocol}://${host}${session.character_avatar}`;
          } else {
            outMsg.sender_avatar = session.character_avatar;
          }
        }
      }
    }

    res.json({ message: outMsg, receiver_session_id: null });
  } catch (error) {
    console.error('AI生成回复错误:', error);
    // 生成失败：退还本次预扣的 credits / 免费额度，避免"白扣"
    await refundAICharge();
    const msg = (error && error.message) ? String(error.message) : '';
    if (error && error.code === 'AI_CONFIG_MISSING_KEY') {
      return res.status(500).json({ error: msg });
    }
    if (msg.toLowerCase().includes('api key') || msg.toLowerCase().includes('apikey')) {
      return res.status(500).json({ error: 'AI配置错误：请检查 API Key' });
    }
    res.status(500).json({ error: '生成AI回复失败（上游模型服务不可用或网络异常）' });
  }
});

module.exports = router;
