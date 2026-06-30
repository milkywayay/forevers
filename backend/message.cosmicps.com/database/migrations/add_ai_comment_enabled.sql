-- 为friendships表添加ai_comment_enabled字段
ALTER TABLE friendships ADD COLUMN ai_comment_enabled BOOLEAN DEFAULT FALSE;

-- 更新已有的deleted状态好友关系，默认启用AI评论
UPDATE friendships SET ai_comment_enabled = TRUE WHERE status = 'deleted';

-- 为moment_comments表添加is_ai和ai_friend_id字段
ALTER TABLE moment_comments ADD COLUMN is_ai BOOLEAN DEFAULT FALSE;
ALTER TABLE moment_comments ADD COLUMN ai_friend_id INT NULL;