-- 查询昵称或邮箱包含"lia"的用户
-- 在服务器上运行: mysql -u root -p message < query_lia_sql.sql
-- 或者: mysql -u root -p message -e "source query_lia_sql.sql"

-- 1. 精确匹配昵称
SELECT id, email, nickname, avatar_url, created_at 
FROM users 
WHERE nickname = 'lia';

-- 2. 大小写不敏感匹配昵称
SELECT id, email, nickname, avatar_url 
FROM users 
WHERE LOWER(nickname) = LOWER('lia');

-- 3. 模糊匹配（昵称包含lia）
SELECT id, email, nickname, avatar_url 
FROM users 
WHERE nickname LIKE '%lia%' OR LOWER(nickname) LIKE LOWER('%lia%');

-- 4. 搜索邮箱和昵称（使用修复后的搜索逻辑）
SELECT id, email, nickname, avatar_url 
FROM users 
WHERE (
  LOWER(email) LIKE LOWER('%lia%') 
  OR (nickname IS NOT NULL AND nickname != '' AND LOWER(TRIM(nickname)) LIKE LOWER('%lia%'))
)
LIMIT 20;

-- 5. 所有包含"lia"的用户（包括邮箱）
SELECT id, email, nickname, avatar_url, created_at
FROM users 
WHERE email LIKE '%lia%' 
   OR nickname LIKE '%lia%' 
   OR LOWER(email) LIKE LOWER('%lia%') 
   OR LOWER(nickname) LIKE LOWER('%lia%')
ORDER BY id DESC 
LIMIT 20;
