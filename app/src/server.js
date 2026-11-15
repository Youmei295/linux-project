const express = require('express');
const app = express();
app.use(express.json());

const PORT = process.env.APP_PORT || 8000;

// Endpoint kiểm tra sức khỏe hệ thống (M5 sẽ dùng cái này để monitor)
app.get('/healthz', (req, res) => {
    res.status(200).json({ status: 'ok', framework: 'nodejs' });
});

// Endpoint đọc (stub)
app.get('/api/notes', (req, res) => {
    res.json([{ id: 1, title: 'Stub Note', body: 'This is a stub' }]);
});

// Endpoint ghi (stub)
app.post('/api/notes', (req, res) => {
    res.status(201).json({ message: 'Note created (stub)', data: req.body });
});

if (require.main === module) {
    // Chỉ lắng nghe (listen) khi chạy trực tiếp file server.js (node src/server.js)
    app.listen(PORT, '127.0.0.1', () => {
        console.log(`Node.js app listening on 127.0.0.1:${PORT}`);
    });
}

// Thêm dòng này để export app ra cho file test sử dụng
module.exports = app;