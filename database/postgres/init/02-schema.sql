-- Chuyen context sang database ung dung de thao tac
\c notesdb;

-- Dinh nghia cau truc luu tru ghi chu chinh
CREATE TABLE IF NOT EXISTS notes (
    id SERIAL PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    body TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tang toc do truy van phan trang theo thoi gian
CREATE INDEX IF NOT EXISTS idx_notes_created_at ON notes(created_at);

-- Cho phep ung dung truy cap khong gian ten mac dinh
GRANT USAGE ON SCHEMA public TO notes_app;

-- Cap quyen thao tac du lieu, chan quyen xoa bang
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE notes TO notes_app;

-- Cho phep ung dung lay ID tu tang khi Insert
GRANT USAGE, SELECT ON SEQUENCE notes_id_seq TO notes_app;
