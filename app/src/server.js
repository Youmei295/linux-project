const express = require('express');
const { Pool } = require('pg');
const fs = require('fs');
const path = require('path');

// Đọc env local nếu có; production lấy EnvironmentFile từ systemd.
const envFile = process.env.ENV_FILE || path.resolve(__dirname, '../env/app.env');
if (fs.existsSync(envFile)) {
    require('dotenv').config({ path: envFile });
}

const app = express();
app.use(express.json());

const PORT = process.env.APP_PORT || 8000;

// Khởi tạo Connection Pool tới PostgreSQL bằng DSN
const pool = new Pool({
    connectionString: process.env.DATABASE_URL,
});

// Endpoint kiểm tra sức khỏe hệ thống (giữ nguyên cho M5 monitor)
app.get('/healthz', (req, res) => {
    res.status(200).json({ status: 'ok', framework: 'nodejs' });
});

// Endpoint ĐỌC dữ liệu thật từ Database
app.get('/api/notes', async (req, res) => {
    try {
        // Lấy dữ liệu từ bảng notes, sắp xếp mới nhất lên đầu
        const result = await pool.query('SELECT * FROM notes ORDER BY created_at DESC');
        res.status(200).json(result.rows);
    } catch (error) {
        console.error('Lỗi lấy dữ liệu:', error);
        res.status(500).json({ error: 'Lỗi server khi đọc CSDL' });
    }
});

// Endpoint GHI dữ liệu thật vào Database
app.post('/api/notes', async (req, res) => {
    const { title, body } = req.body;

    // Validate cơ bản
    if (!title) {
        return res.status(400).json({ error: 'Thiếu tiêu đề (title) bắt buộc' });
    }

    try {
        // Dùng tham số hóa ($1, $2) để chèn dữ liệu, chống SQL Injection
        // Lệnh RETURNING * giúp trả về luôn dòng dữ liệu vừa được tạo
        const result = await pool.query(
            'INSERT INTO notes (title, body) VALUES ($1, $2) RETURNING *',
            [title, body]
        );
        res.status(201).json({ message: 'Note created', data: result.rows[0] });
    } catch (error) {
        console.error('Lỗi ghi dữ liệu:', error);
        res.status(500).json({ error: 'Lỗi server khi ghi CSDL' });
    }
});

if (require.main === module) {
    app.listen(PORT, '127.0.0.1', () => {
        console.log(`Node.js app listening on 127.0.0.1:${PORT}`);
    });
}

module.exports = app;