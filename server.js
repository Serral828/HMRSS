const express = require('express');
const cors = require('cors');
const sqlite3 = require('sqlite3').verbose();
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const axios = require('axios');
require('dotenv').config();

const app = express();
app.use(cors());
app.use(express.json({ limit: '1mb' }));

const PORT = Number(process.env.PORT || 3000);
const JWT_SECRET = process.env.JWT_SECRET || 'hmrss-secret';
const SILICONFLOW_API_KEY = process.env.SILICONFLOW_API_KEY || '';
const SILICONFLOW_MODEL = process.env.SILICONFLOW_MODEL || 'deepseek-ai/DeepSeek-V3';
const SILICONFLOW_URL = process.env.SILICONFLOW_URL || 'https://api.siliconflow.cn/v1/chat/completions';
const MAX_MONTHLY_USAGE = Number(process.env.MAX_MONTHLY_USAGE || 200);
const MOCK_AI = String(process.env.MOCK_AI || 'false') === 'true';

const db = new sqlite3.Database('./hmrss.db');

db.serialize(() => {
    db.run(`
    CREATE TABLE IF NOT EXISTS users (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      email TEXT UNIQUE NOT NULL,
      password_hash TEXT NOT NULL,
      username TEXT,
      avatar TEXT,
      plan TEXT NOT NULL DEFAULT 'free',
      expire_at TEXT,
      used_count INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
  `);

    db.run(`ALTER TABLE users ADD COLUMN username TEXT`, () => {});
    db.run(`ALTER TABLE users ADD COLUMN avatar TEXT`, () => {});

    db.run(`
    CREATE TABLE IF NOT EXISTS ai_usage_logs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id INTEGER NOT NULL,
      action_type TEXT NOT NULL,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
  `);

    db.run(`
    CREATE TABLE IF NOT EXISTS forum_posts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id INTEGER NOT NULL,
      title TEXT NOT NULL,
      content TEXT NOT NULL,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
  `);

    db.run(`
    CREATE TABLE IF NOT EXISTS forum_comments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      post_id INTEGER NOT NULL,
      user_id INTEGER NOT NULL,
      content TEXT NOT NULL,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
  `);

    db.run(`
    CREATE TABLE IF NOT EXISTS forum_votes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      post_id INTEGER NOT NULL,
      user_id INTEGER NOT NULL,
      value INTEGER NOT NULL,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      UNIQUE(post_id, user_id)
    )
  `);
});

function run(sql, params = []) {
    return new Promise((resolve, reject) => {
        db.run(sql, params, function (err) {
            if (err) reject(err);
            else resolve(this);
        });
    });
}

function get(sql, params = []) {
    return new Promise((resolve, reject) => {
        db.get(sql, params, (err, row) => {
            if (err) reject(err);
            else resolve(row);
        });
    });
}

function all(sql, params = []) {
    return new Promise((resolve, reject) => {
        db.all(sql, params, (err, rows) => {
            if (err) reject(err);
            else resolve(rows);
        });
    });
}

function makeToken(user) {
    return jwt.sign(
        { userId: user.id, email: user.email },
        JWT_SECRET,
        { expiresIn: '30d' }
    );
}

function auth(req, res, next) {
    const header = req.headers.authorization || '';
    const token = header.replace('Bearer ', '');

    try {
        req.user = jwt.verify(token, JWT_SECRET);
        next();
    } catch {
        res.status(401).json({ error: '请先登录' });
    }
}

function isVip(user) {
    return user.plan === 'monthly' && user.expire_at && new Date(user.expire_at) > new Date();
}

function extendMonthlyExpireAt(user) {
    const now = new Date();
    let baseDate = now;

    if (user && user.plan === 'monthly' && user.expire_at) {
        const currentExpireDate = new Date(user.expire_at);
        if (!Number.isNaN(currentExpireDate.getTime()) && currentExpireDate > now) {
            baseDate = currentExpireDate;
        }
    }

    baseDate.setMonth(baseDate.getMonth() + 1);
    return baseDate.toISOString();
}

function publicUser(user) {
    return {
        id: user.id,
        email: user.email,
        username: user.username || '',
        avatar: user.avatar || '',
        plan: user.plan,
        expireAt: user.expire_at,
        usedCount: user.used_count,
        vip: isVip(user)
    };
}

async function callSiliconFlow(prompt) {
    if (MOCK_AI || !SILICONFLOW_API_KEY) {
        return `这是模拟 AI 返回结果：${prompt.slice(0, 120)}...`;
    }

    const response = await axios.post(
        SILICONFLOW_URL,
        {
            model: SILICONFLOW_MODEL,
            messages: [
                {
                    role: 'user',
                    content: prompt
                }
            ],
            temperature: 0.7,
            max_tokens: 8192,
            enable_thinking: false
        },
        {
            headers: {
                Authorization: `Bearer ${SILICONFLOW_API_KEY}`,
                'Content-Type': 'application/json'
            },
            timeout: 240000
        }
    );

    if (
        response.data &&
        response.data.choices &&
        response.data.choices[0] &&
        response.data.choices[0].message &&
        response.data.choices[0].message.content
    ) {
        return response.data.choices[0].message.content;
    }

    return 'AI 没有返回内容';
}

async function getCurrentUser(req) {
    return await get(`SELECT * FROM users WHERE id = ?`, [req.user.userId]);
}

async function checkVip(req, res) {
    const user = await getCurrentUser(req);

    if (!user) {
        res.status(401).json({ error: '账号不存在，请重新登录' });
        return null;
    }

    if (!isVip(user)) {
        res.status(403).json({ error: '请先开通包月套餐' });
        return null;
    }

    if (user.used_count >= MAX_MONTHLY_USAGE) {
        res.status(403).json({ error: '本月套餐次数已用完' });
        return null;
    }

    return user;
}

async function addUsage(userId, type) {
    await run(`UPDATE users SET used_count = used_count + 1 WHERE id = ?`, [userId]);
    await run(
        `INSERT INTO ai_usage_logs (user_id, action_type) VALUES (?, ?)`,
        [userId, type]
    );
}

app.get('/api/health', (req, res) => {
    res.json({ ok: true, name: 'hmrss-api' });
});

app.post('/api/auth/register', async (req, res) => {
    try {
        const email = String(req.body.email || '').trim();
        const password = String(req.body.password || '');

        if (!email || !password) {
            res.status(400).json({ error: '邮箱和密码不能为空' });
            return;
        }

        if (password.length < 6) {
            res.status(400).json({ error: '密码至少 6 位' });
            return;
        }

        const passwordHash = await bcrypt.hash(password, 10);

        await run(
            `INSERT INTO users (email, password_hash) VALUES (?, ?)`,
            [email, passwordHash]
        );

        const user = await get(`SELECT * FROM users WHERE email = ?`, [email]);

        res.json({
            token: makeToken(user),
            user: publicUser(user)
        });
    } catch (err) {
        res.status(400).json({ error: '注册失败，邮箱可能已存在' });
    }
});

app.post('/api/auth/login', async (req, res) => {
    try {
        const email = String(req.body.email || '').trim();
        const password = String(req.body.password || '');

        const user = await get(`SELECT * FROM users WHERE email = ?`, [email]);

        if (!user) {
            res.status(401).json({ error: '邮箱或密码错误' });
            return;
        }

        const ok = await bcrypt.compare(password, user.password_hash);

        if (!ok) {
            res.status(401).json({ error: '邮箱或密码错误' });
            return;
        }

        res.json({
            token: makeToken(user),
            user: publicUser(user)
        });
    } catch {
        res.status(500).json({ error: '登录失败' });
    }
});

app.get('/api/plan/status', auth, async (req, res) => {
    try {
        const user = await getCurrentUser(req);
        res.json(publicUser(user));
    } catch {
        res.status(500).json({ error: '查询套餐失败' });
    }
});

app.post('/api/plan/activate', auth, async (req, res) => {
    try {
        const currentUser = await getCurrentUser(req);
        if (!currentUser) {
            res.status(401).json({ error: '账号不存在，请重新登录' });
            return;
        }

        const expireAt = extendMonthlyExpireAt(currentUser);

        await run(
            `UPDATE users SET plan = 'monthly', expire_at = ?, used_count = 0 WHERE id = ?`,
            [expireAt, req.user.userId]
        );

        const user = await getCurrentUser(req);

        res.json({
            success: true,
            message: '模拟支付成功，包月套餐已开通',
            user: publicUser(user)
        });
    } catch {
        res.status(500).json({ error: '开通套餐失败' });
    }
});

app.post('/api/ai/summary', auth, async (req, res) => {
    try {
        const user = await checkVip(req, res);
        if (!user) return;

        const title = String(req.body.title || '');
        const content = String(req.body.content || '');

        const prompt = `请用中文总结下面这篇文章，要求简洁清楚：\n标题：${title}\n正文：${content}`;

        const summary = await callSiliconFlow(prompt);
        await addUsage(user.id, 'summary');

        res.json({
            summary,
            usedCount: user.used_count + 1,
            maxUsage: MAX_MONTHLY_USAGE
        });
    } catch (err) {
        res.status(500).json({ error: '生成总结失败' });
    }
});

app.post('/api/ai/translate', auth, async (req, res) => {
    try {
        const user = await checkVip(req, res);
        if (!user) return;

        const content = String(req.body.content || '');
        const language = String(req.body.language || '中文');

        const prompt = `请把下面内容翻译成${language}，只返回译文：\n${content}`;

        const translation = await callSiliconFlow(prompt);
        await addUsage(user.id, 'translate');

        res.json({
            translation,
            usedCount: user.used_count + 1,
            maxUsage: MAX_MONTHLY_USAGE
        });
    } catch {
        res.status(500).json({ error: '生成翻译失败' });
    }
});

app.get('/api/usage/logs', auth, async (req, res) => {
    try {
        const logs = await all(
            `SELECT * FROM ai_usage_logs WHERE user_id = ? ORDER BY created_at DESC LIMIT 20`,
            [req.user.userId]
        );

        res.json({ logs });
    } catch {
        res.status(500).json({ error: '查询使用记录失败' });
    }
});

function normalizeForumUser(user) {
    return {
        id: user.user_id || user.id,
        email: user.email || '',
        username: user.username || 'RSS 用户',
        avatar: user.avatar || ''
    };
}

function publicForumPost(row) {
    return {
        id: row.id,
        title: row.title,
        content: row.content,
        createdAt: row.created_at,
        likes: row.likes || 0,
        dislikes: row.dislikes || 0,
        commentCount: row.comment_count || 0,
        myVote: row.my_vote || 0,
        author: normalizeForumUser(row)
    };
}

function publicForumComment(row) {
    return {
        id: row.id,
        postId: row.post_id,
        content: row.content,
        createdAt: row.created_at,
        author: normalizeForumUser(row)
    };
}

function publicForumMessage(row) {
    return {
        id: row.id,
        postId: row.post_id,
        postTitle: row.post_title,
        content: row.content,
        createdAt: row.created_at,
        commenter: normalizeForumUser(row)
    };
}

app.get('/api/forum/profile', auth, async (req, res) => {
    try {
        const user = await getCurrentUser(req);
        if (!user) {
            res.status(401).json({ error: '账号不存在，请重新登录' });
            return;
        }
        res.json({ user: publicUser(user) });
    } catch {
        res.status(500).json({ error: '查询资料失败' });
    }
});

app.post('/api/forum/profile', auth, async (req, res) => {
    try {
        const username = String(req.body.username || '').trim();
        const avatar = String(req.body.avatar || '').trim();

        if (!username) {
            res.status(400).json({ error: '用户名不能为空' });
            return;
        }

        await run(
            `UPDATE users SET username = ?, avatar = ? WHERE id = ?`,
            [username.slice(0, 24), avatar.slice(0, 12000), req.user.userId]
        );

        const user = await getCurrentUser(req);
        res.json({ user: publicUser(user) });
    } catch {
        res.status(500).json({ error: '保存资料失败' });
    }
});

app.get('/api/forum/posts', auth, async (req, res) => {
    try {
        const rows = await all(
            `SELECT p.id, p.title, p.content, p.created_at, u.id AS user_id, u.email, u.username, u.avatar,
              COALESCE(SUM(CASE WHEN v.value = 1 THEN 1 ELSE 0 END), 0) AS likes,
              COALESCE(SUM(CASE WHEN v.value = -1 THEN 1 ELSE 0 END), 0) AS dislikes,
              (SELECT COUNT(*) FROM forum_comments c WHERE c.post_id = p.id) AS comment_count,
              COALESCE((SELECT value FROM forum_votes mv WHERE mv.post_id = p.id AND mv.user_id = ?), 0) AS my_vote
             FROM forum_posts p
             JOIN users u ON u.id = p.user_id
             LEFT JOIN forum_votes v ON v.post_id = p.id
             GROUP BY p.id
             ORDER BY p.created_at DESC
             LIMIT 50`,
            [req.user.userId]
        );

        res.json({ posts: rows.map(publicForumPost) });
    } catch {
        res.status(500).json({ error: '查询帖子失败' });
    }
});

app.post('/api/forum/posts', auth, async (req, res) => {
    try {
        const title = String(req.body.title || '').trim();
        const content = String(req.body.content || '').trim();

        if (!title || !content) {
            res.status(400).json({ error: '标题和内容不能为空' });
            return;
        }

        await run(
            `INSERT INTO forum_posts (user_id, title, content) VALUES (?, ?, ?)`,
            [req.user.userId, title.slice(0, 80), content.slice(0, 2000)]
        );

        res.json({ success: true });
    } catch {
        res.status(500).json({ error: '发布帖子失败' });
    }
});

app.get('/api/forum/posts/:postId/comments', auth, async (req, res) => {
    try {
        const postId = Number(req.params.postId || 0);
        const rows = await all(
            `SELECT c.id, c.post_id, c.content, c.created_at, u.id AS user_id, u.email, u.username, u.avatar
             FROM forum_comments c
             JOIN users u ON u.id = c.user_id
             WHERE c.post_id = ?
             ORDER BY c.created_at ASC
             LIMIT 80`,
            [postId]
        );

        res.json({ comments: rows.map(publicForumComment) });
    } catch {
        res.status(500).json({ error: '查询评论失败' });
    }
});

app.post('/api/forum/posts/:postId/comments', auth, async (req, res) => {
    try {
        const postId = Number(req.params.postId || 0);
        const content = String(req.body.content || '').trim();

        if (!postId || !content) {
            res.status(400).json({ error: '评论不能为空' });
            return;
        }

        await run(
            `INSERT INTO forum_comments (post_id, user_id, content) VALUES (?, ?, ?)`,
            [postId, req.user.userId, content.slice(0, 800)]
        );

        res.json({ success: true });
    } catch {
        res.status(500).json({ error: '发布评论失败' });
    }
});

app.get('/api/forum/messages', auth, async (req, res) => {
    try {
        const rows = await all(
            `SELECT c.id, c.post_id, c.content, c.created_at, p.title AS post_title,
                    u.id AS user_id, u.email, u.username, u.avatar
             FROM forum_comments c
             JOIN forum_posts p ON p.id = c.post_id
             JOIN users u ON u.id = c.user_id
             WHERE p.user_id = ? AND c.user_id != ?
             ORDER BY c.created_at DESC
             LIMIT 80`,
            [req.user.userId, req.user.userId]
        );

        res.json({ messages: rows.map(publicForumMessage) });
    } catch {
        res.status(500).json({ error: '查询消息失败' });
    }
});

app.post('/api/forum/posts/:postId/vote', auth, async (req, res) => {
    try {
        const postId = Number(req.params.postId || 0);
        const value = Number(req.body.value || 0);

        if (!postId || (value !== 1 && value !== -1 && value !== 0)) {
            res.status(400).json({ error: '投票参数错误' });
            return;
        }

        if (value === 0) {
            await run(`DELETE FROM forum_votes WHERE post_id = ? AND user_id = ?`, [postId, req.user.userId]);
        } else {
            await run(
                `INSERT INTO forum_votes (post_id, user_id, value) VALUES (?, ?, ?)
                 ON CONFLICT(post_id, user_id) DO UPDATE SET value = excluded.value`,
                [postId, req.user.userId, value]
            );
        }

        res.json({ success: true });
    } catch {
        res.status(500).json({ error: '投票失败' });
    }
});

app.listen(PORT, '0.0.0.0', () => {
    console.log(`HMRSS API running at http://0.0.0.0:${PORT}`);
});
