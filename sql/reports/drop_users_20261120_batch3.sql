-- ============================================================
-- 删除账号：yuanjinqinci@immersivetranslate.com（最后一个 immersivetranslate 域账号）
-- 生成：2026-11-20 12:38（只读核查后生成，本脚本未在库上执行）
-- 延续 batch1/batch2 清理动作
--
-- 语法：DROP USER [IF EXISTS] <name>
-- ⚠️ 邮箱含 '@' '.'，必须双引号（或反引号），裸名报 unexpected '@'；单引号无效。
--
-- 前置核查（2026-11-20 12:38，只读）：
--   jwt / roles=account_admin / default_role='' / disabled=False；
--   显式授权 5 条（ALL ON *.* + immdata/imt_dwd_data/webdata SELECT + babel_novel CREATE），OWNERSHIP=0；
--   无对象/库/任务/stage/stream 归属，无活跃会话 ⇒ 无阻塞。
--   account_admin 仍有 11 个持有者（删后 10）⇒ 不删角色。
--   ⚠️ 该账号在控制台「组织成员」页（显示名 袁锦沁慈、控制台角色 readonly_role），
--      SQL DROP 后控制台成员记录可能残留，需到控制台「组织成员/已移除」页手动移除。
-- ============================================================

DROP USER IF EXISTS "yuanjinqinci@immersivetranslate.com";

-- 备选（双引号报错时用反引号）：
-- DROP USER IF EXISTS `yuanjinqinci@immersivetranslate.com`;

-- ============================================================
-- 执行后复核：以下均应返回 0 行
-- SELECT * FROM system.users WHERE name='yuanjinqinci@immersivetranslate.com';
-- SELECT * FROM system.users WHERE lower(name) LIKE '%immersivetranslate.com%';
-- 参考：账号总数 23 → 22；account_admin 持有者 11 → 10。
-- ============================================================
