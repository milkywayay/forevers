#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
生成三个数据库的 E-R 图（PNG），供论文使用。
依赖：pip install graphviz，且系统已安装 graphviz（Mac: brew install graphviz）
输出：thesis-figures/er-message_db.png, er-mem_db.png, er-dai_db.png
"""

from pathlib import Path

def main():
    try:
        import graphviz
    except ImportError:
        print("请先安装：pip install graphviz，并安装系统 graphviz（Mac: brew install graphviz）")
        return 1

    base = Path(__file__).resolve().parent.parent
    out_dir = base / "thesis-figures"
    out_dir.mkdir(exist_ok=True)

    # -------- message_db (浮生寰语) --------
    g1 = graphviz.Digraph(name="message_db ER", format="png", engine="dot")
    g1.attr(rankdir="TB", splines="polyline", nodesep="0.65", ranksep="0.75", fontname="SimSun")
    g1.attr("node", shape="box", style="rounded,filled", fillcolor="lightgray", fontname="SimSun", margin="0.2,0.15")
    g1.attr("edge", fontname="SimSun", fontsize="9", labelfloat="true", labeldistance="2.5")

    g1.node("users", "users\n(id PK, email, nickname,\npassword_hash, avatar_url)")
    g1.node("user_accounts", "user_accounts\n(device_id, user_id FK)")
    g1.node("chat_sessions", "chat_sessions\n(id PK, user_id FK,\nchat_type, target_user_id FK,\nvirtual_character_id FK)")
    g1.node("messages", "messages\n(id PK, session_id FK,\nsender_id FK, receiver_id FK,\ncontent, message_type)")
    g1.node("virtual_characters", "virtual_characters\n(id PK, user_id FK,\nname, personality)")
    g1.node("verification_codes", "verification_codes\n(id PK, identifier,\ncode, type, expires_at)")
    g1.node("friendships", "friendships\n(id PK, user_id FK,\nfriend_id FK, status,\nai_comment_enabled)")
    g1.node("moments", "moments\n(id PK, user_id FK,\ncontent, images, video_url)")
    g1.node("moment_likes", "moment_likes\n(moment_id FK, user_id FK,\nis_ai, ai_friend_id)")
    g1.node("moment_comments", "moment_comments\n(moment_id FK, user_id FK,\ncontent, is_ai, reply_to_id)")
    g1.node("notifications", "notifications\n(id PK, user_id FK,\ntype, actor_id, moment_id)")
    g1.node("iap_transactions", "iap_transactions\n(user_id FK, transaction_id,\nproduct_id, bundle_id)")

    g1.edge("users", "user_accounts", label="1..*")
    g1.edge("users", "chat_sessions", label="1..*")
    g1.edge("users", "virtual_characters", label="1..*")
    g1.edge("users", "friendships", label="1..*")
    g1.edge("users", "moments", label="1..*")
    g1.edge("users", "notifications", label="1..*")
    g1.edge("users", "iap_transactions", label="1..*")
    g1.edge("chat_sessions", "messages", label="1..*")
    g1.edge("virtual_characters", "chat_sessions", label="0..*")
    g1.edge("moments", "moment_likes", label="1..*")
    g1.edge("moments", "moment_comments", label="1..*")

    out1 = out_dir / "er-message_db"
    g1.render(out1, cleanup=True)
    print(f"已生成：{out1}.png")

    # -------- mem_db (浮生寰员) --------
    g2 = graphviz.Digraph(name="mem_db ER", format="png", engine="dot")
    g2.attr(rankdir="TB", splines="polyline", nodesep="0.65", ranksep="0.75", fontname="SimSun")
    g2.attr("node", shape="box", style="rounded,filled", fillcolor="lightblue", fontname="SimSun", margin="0.2,0.15")
    g2.attr("edge", fontname="SimSun", fontsize="9", labelfloat="true", labeldistance="2.5")

    g2.node("merchants", "merchants\n(id PK, email,\nfusheng_user_id, nickname)")
    g2.node("stores", "stores\n(id PK, merchant_id FK,\nname, description)")
    g2.node("store_members", "store_members\n(id PK, store_id FK,\nname, phone, points)")
    g2.node("point_transactions", "point_transactions\n(id PK, store_id FK,\nmember_id FK, delta,\nbalance_after)")
    g2.node("operation_logs", "operation_logs\n(id PK, merchant_id FK,\nstore_id FK, action)")
    g2.node("redemption_products", "redemption_products\n(id PK, store_id FK,\nname, points_cost, stock)")
    g2.node("redemption_records", "redemption_records\n(id PK, store_id FK,\nmember_id FK, product_id FK,\npoints_cost)")

    g2.edge("merchants", "stores", label="1..*")
    g2.edge("merchants", "operation_logs", label="1..*")
    g2.edge("stores", "store_members", label="1..*")
    g2.edge("stores", "point_transactions", label="1..*")
    g2.edge("stores", "redemption_products", label="1..*")
    g2.edge("stores", "redemption_records", label="1..*")
    g2.edge("store_members", "point_transactions", label="1..*")
    g2.edge("store_members", "redemption_records", label="1..*")
    g2.edge("redemption_products", "redemption_records", label="1..*")

    out2 = out_dir / "er-mem_db"
    g2.render(out2, cleanup=True)
    print(f"已生成：{out2}.png")

    # -------- dai_db (浮生寰代) --------
    g3 = graphviz.Digraph(name="dai_db ER", format="png", engine="dot")
    g3.attr(rankdir="TB", splines="polyline", nodesep="0.65", ranksep="0.75", fontname="SimSun")
    g3.attr("node", shape="box", style="rounded,filled", fillcolor="lightgreen", fontname="SimSun", margin="0.2,0.15")
    g3.attr("edge", fontname="SimSun", fontsize="9", labelfloat="true", labeldistance="2.5")

    g3.node("User", "User\n(id PK, email,\npassword_hash)")
    g3.node("Certification", "Certification\n(id PK, user_id FK,\ntype, status,\ntoken_hash)")
    g3.node("CertificationFile", "CertificationFile\n(id PK, certification_id FK)")
    g3.node("Submission", "Submission\n(id PK, user_id FK,\nstatus, token_hash)")
    g3.node("SubmissionFile", "SubmissionFile\n(id PK, submission_id FK)")

    g3.edge("User", "Certification", label="1..*")
    g3.edge("User", "Submission", label="1..*")
    g3.edge("Certification", "CertificationFile", label="1..*")
    g3.edge("Submission", "SubmissionFile", label="1..*")

    out3 = out_dir / "er-dai_db"
    g3.render(out3, cleanup=True)
    print(f"已生成：{out3}.png")

    # -------- 系统总体架构图 --------
    g0 = graphviz.Digraph(name="arch", format="png", engine="dot")
    g0.attr(rankdir="TB", splines="polyline", nodesep="0.7", ranksep="0.8")
    g0.attr("node", shape="box", style="rounded,filled", fontsize="11", margin="0.2,0.15")
    g0.attr("edge", fontsize="9", labelfloat="true", labeldistance="2.5")
    g0.node("portal", "统一门户\nfushenghui.cosmicps.com\n(静态 HTML)", fillcolor="lightyellow")
    g0.node("msg", "浮生寰语后端\nmessage.cosmicps.com\nNode.js + MySQL", fillcolor="lightgray")
    g0.node("mem", "浮生寰员后端\nmem.cosmicps.com\nNode.js + MySQL", fillcolor="lightblue")
    g0.node("dai", "浮生寰代后端\ndai.cosmicps.com\nFastAPI + SQLite/MySQL", fillcolor="lightgreen")
    g0.node("admin", "管理后台\nmessage.cosmicps.com/admin", fillcolor="lavender")
    g0.node("client_yu", "浮生寰语\niOS/Android", fillcolor="white")
    g0.node("client_yuan", "浮生寰员\niOS/Android", fillcolor="white")
    g0.node("client_dai", "浮生寰代\niOS/Android", fillcolor="white")
    g0.edge("portal", "msg", label="链接")
    g0.edge("portal", "mem", label="链接")
    g0.edge("portal", "dai", label="链接")
    g0.edge("client_yu", "msg", label="REST+Socket")
    g0.edge("client_yuan", "mem", label="REST")
    g0.edge("client_dai", "dai", label="REST")
    g0.edge("admin", "msg", label="API")
    g0.edge("mem", "msg", label="verify")
    g0.edge("admin", "dai", label="healthz")
    out0 = out_dir / "arch-overview"
    g0.render(out0, cleanup=True)
    print(f"已生成：{out0}.png")

    # -------- 浮生寰语 用户-会话-消息 详细 E-R 图 --------
    g1a = graphviz.Digraph(name="er_message_chat", format="png", engine="dot")
    g1a.attr(rankdir="TB", splines="polyline", nodesep="0.65", ranksep="0.75")
    g1a.attr("node", shape="box", style="rounded,filled", fillcolor="lightgray", margin="0.2,0.15")
    g1a.attr("edge", labelfloat="true", labeldistance="2.5")
    g1a.node("u", "users\n(id PK, email,\nnickname, avatar_url)")
    g1a.node("ua", "user_accounts\n(device_id, user_id FK)")
    g1a.node("cs", "chat_sessions\n(id PK, user_id FK,\nchat_type, target_user_id FK,\nvirtual_character_id FK)")
    g1a.node("msg", "messages\n(id PK, session_id FK,\nsender_id FK, receiver_id FK,\ncontent, message_type,\nfile_url, is_ai_generated)")
    g1a.node("vc", "virtual_characters\n(id PK, user_id FK,\nname, personality)")
    g1a.edge("u", "ua", label="1..*")
    g1a.edge("u", "cs", label="1..*")
    g1a.edge("u", "vc", label="1..*")
    g1a.edge("vc", "cs", label="0..*")
    g1a.edge("cs", "msg", label="1..*")
    out1a = out_dir / "er-message-chat"
    g1a.render(out1a, cleanup=True)
    print(f"已生成：{out1a}.png")

    # -------- 浮生寰语 朋友圈与好友 E-R 图 --------
    g1b = graphviz.Digraph(name="er_message_moments", format="png", engine="dot")
    g1b.attr(rankdir="TB", splines="polyline", nodesep="0.65", ranksep="0.75")
    g1b.attr("node", shape="box", style="rounded,filled", fillcolor="lightgray", margin="0.2,0.15")
    g1b.attr("edge", labelfloat="true", labeldistance="2.5")
    g1b.node("users", "users\n(id PK, nickname)")
    g1b.node("friendships", "friendships\n(user_id FK, friend_id FK,\nstatus, ai_comment_enabled)")
    g1b.node("moments", "moments\n(id PK, user_id FK,\ncontent, images, video_url)")
    g1b.node("moment_likes", "moment_likes\n(moment_id FK, user_id FK,\nis_ai, ai_friend_id)")
    g1b.node("moment_comments", "moment_comments\n(moment_id FK, user_id FK,\ncontent, is_ai, reply_to_id)")
    g1b.node("notifications", "notifications\n(user_id FK, type,\nactor_id, moment_id)")
    g1b.edge("users", "friendships", label="1..*")
    g1b.edge("users", "moments", label="1..*")
    g1b.edge("users", "notifications", label="1..*")
    g1b.edge("moments", "moment_likes", label="1..*")
    g1b.edge("moments", "moment_comments", label="1..*")
    g1b.edge("moment_likes", "notifications", style="dashed")
    g1b.edge("moment_comments", "notifications", style="dashed")
    out1b = out_dir / "er-message-moments"
    g1b.render(out1b, cleanup=True)
    print(f"已生成：{out1b}.png")

    # -------- 浮生寰员 会员与积分 详细 E-R 图 --------
    g2a = graphviz.Digraph(name="er_mem_points", format="png", engine="dot")
    g2a.attr(rankdir="TB", splines="polyline", nodesep="0.65", ranksep="0.75")
    g2a.attr("node", shape="box", style="rounded,filled", fillcolor="lightblue", margin="0.2,0.15")
    g2a.attr("edge", labelfloat="true", labeldistance="2.5")
    g2a.node("merchants", "merchants\n(id PK, fusheng_user_id)")
    g2a.node("stores", "stores\n(id PK, merchant_id FK)")
    g2a.node("store_members", "store_members\n(id PK, store_id FK,\nname, phone, points)")
    g2a.node("point_tx", "point_transactions\n(store_id FK, member_id FK,\ndelta, balance_after)")
    g2a.node("products", "redemption_products\n(store_id FK, points_cost,\nstock)")
    g2a.node("records", "redemption_records\n(member_id FK, product_id FK,\npoints_cost)")
    g2a.edge("merchants", "stores", label="1..*")
    g2a.edge("stores", "store_members", label="1..*")
    g2a.edge("stores", "point_tx", label="1..*")
    g2a.edge("stores", "products", label="1..*")
    g2a.edge("store_members", "point_tx", label="1..*")
    g2a.edge("store_members", "records", label="1..*")
    g2a.edge("products", "records", label="1..*")
    out2a = out_dir / "er-mem-points"
    g2a.render(out2a, cleanup=True)
    print(f"已生成：{out2a}.png")

    # -------- 统一认证（账号源登录）流程图：用端口与标签距离/角度避免文字-箭头、文字-文字重叠 --------
    g4 = graphviz.Digraph(name="auth_flow", format="png", engine="dot")
    g4.attr(rankdir="LR", splines="line", nodesep="0.7", ranksep="1.15", fontname="SimSun")
    g4.attr("node", shape="box", style="rounded,filled", fillcolor="white", margin="0.25,0.15", fontname="SimSun", fontsize="11")
    g4.attr("edge", fontname="SimSun", fontsize="10", labelfloat="true", labeldistance="2.8", labelangle="15", minlen="1")
    g4.node("c", "浮生寰员/寰代\n客户端")
    g4.node("b", "浮生寰员/寰代\n后端")
    g4.node("m", "账号源服务\n/api/auth/verify")
    g4.node("db", "本地 DB\n(merchants/users)")
    # 客户端↔后端：去程走上、回程走下，标签远离箭头
    g4.edge("c", "b", label="① 提交 token", tailport="e", headport="w", labelangle="20", labeldistance="2.5")
    g4.edge("b", "c", label="⑤ 签发 JWT", tailport="s", headport="s", labelangle="-20", labeldistance="2.5")
    # 后端↔账号源：去程走上、回程走下
    g4.edge("b", "m", label="② GET verify", tailport="e", headport="w", labelangle="20", labeldistance="2.5")
    g4.edge("m", "b", label="③ 返回 user", tailport="s", headport="s", labelangle="-20", labeldistance="2.5")
    # 后端↔本地 DB
    g4.edge("b", "db", label="④ 查询/创建", tailport="e", headport="w", labeldistance="2.5")
    g4.edge("db", "b", tailport="w", headport="e")
    out4 = out_dir / "auth-flow"
    g4.render(out4, cleanup=True)
    print(f"已生成：{out4}.png")

    return 0


if __name__ == "__main__":
    exit(main())
