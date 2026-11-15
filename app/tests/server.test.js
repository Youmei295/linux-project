const request = require('supertest');
const app = require('../src/server'); // Trỏ đúng về file server.js của bạn

describe('Block 2 - Kiểm thử các endpoint (Stub)', () => {

    // 1. Test cho Health Check (M5 sẽ dùng endpoint này để theo dõi)
    test('GET /healthz - Trả về mã 200 và trạng thái ok', async () => {
        const res = await request(app).get('/healthz');
        expect(res.statusCode).toBe(200);
        expect(res.body).toEqual({
            status: 'ok',
            framework: 'nodejs'
        });
    });

    // 2. Test cho tính năng Đọc dữ liệu (Stub)
    test('GET /api/notes - Trả về danh sách note giả lập', async () => {
        const res = await request(app).get('/api/notes');
        expect(res.statusCode).toBe(200);
        expect(Array.isArray(res.body)).toBeTruthy();
        expect(res.body[0]).toHaveProperty('id', 1);
        expect(res.body[0]).toHaveProperty('title', 'Stub Note');
    });

    // 3. Test cho tính năng Ghi dữ liệu (Stub)
    test('POST /api/notes - Trả về mã 201 và dữ liệu vừa gửi', async () => {
        const newNote = {
            title: 'Học hệ điều hành',
            body: 'Test ghi dữ liệu'
        };

        const res = await request(app)
            .post('/api/notes')
            .send(newNote);

        expect(res.statusCode).toBe(201);
        expect(res.body.message).toBe('Note created (stub)');
        expect(res.body.data).toEqual(newNote);
    });

});