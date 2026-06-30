-- 群聊功能：groups、group_members，chat_sessions 增加 group_id

-- 群表
CREATE TABLE IF NOT EXISTS `groups` (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(128) NOT NULL,
  avatar_url VARCHAR(500),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  INDEX idx_created_at (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 群成员表
CREATE TABLE IF NOT EXISTS group_members (
  group_id INT NOT NULL,
  user_id INT NOT NULL,
  role ENUM('owner', 'admin', 'member') DEFAULT 'member',
  joined_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (group_id, user_id),
  FOREIGN KEY (group_id) REFERENCES `groups`(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_user_id (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- chat_sessions 增加 group_id（需先修改 ENUM 再添加列）
ALTER TABLE chat_sessions
  MODIFY COLUMN chat_type ENUM('real', 'ai_continue', 'virtual', 'group') NOT NULL DEFAULT 'real';

ALTER TABLE chat_sessions
  ADD COLUMN group_id INT NULL AFTER virtual_character_id;
ALTER TABLE chat_sessions
  ADD INDEX idx_group_id (group_id);
ALTER TABLE chat_sessions
  ADD CONSTRAINT fk_chat_sessions_group FOREIGN KEY (group_id) REFERENCES `groups`(id) ON DELETE CASCADE;
