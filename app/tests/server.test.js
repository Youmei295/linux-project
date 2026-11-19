const request = require('supertest');
const app = require('../src/server'); // Trỏ đúng về file server.js

test('GET /healthz - Trả về mã 200 và trạng thái ok', async () => {
    const res = await request(app).get('/healthz');
    expect(res.statusCode).toBe(200);
    expect(res.body).toEqual({
        status: 'ok',
        framework: 'nodejs'
    });
});

const describeWithDb = process.env.DATABASE_URL ? describe : describe.skip;

describeWithDb('Block 3 - Kiểm thử API với Database PostgreSQL thật', () => {

    // 1. Test Đọc dữ liệu thật
    test('GET /api/notes - Trả về danh sách từ Database', async () => {
        const res = await request(app).get('/api/notes');
        expect(res.statusCode).toBe(200);
        expect(Array.isArray(res.body)).toBeTruthy();

        // Kiểm tra cấu trúc của note trả về (phải khớp với schema DB của M4)
        if (res.body.length > 0) {
            expect(res.body[0]).toHaveProperty('id');
            expect(res.body[0]).toHaveProperty('title');
            expect(res.body[0]).toHaveProperty('body');
            expect(res.body[0]).toHaveProperty('created_at');
        }
    });

    // 3. Test Ghi dữ liệu thật
    test('POST /api/notes - Ghi thành công vào Database', async () => {
        const newNote = {
            title: 'Note Test Block 3',
            body: 'Kiểm tra ghi vào PostgreSQL bằng Jest'
        };

        const res = await request(app)
            .post('/api/notes')
            .send(newNote);

        expect(res.statusCode).toBe(201);
        expect(res.body.message).toBe('Note created');

        // Kiểm tra dữ liệu trả về từ lệnh RETURNING *
        expect(res.body.data.title).toBe(newNote.title);
        expect(res.body.data).toHaveProperty('id');
        expect(res.body.data).toHaveProperty('created_at');
    });

});