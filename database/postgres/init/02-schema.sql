-- Ket noi vao database notesdb truoc khi tao bang
\c notesdb;

-- Tao bang notes theo dung contract
CREATE TABLE IF NOT EXISTS notes (
    id SERIAL PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    body TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Tao index tren cot created_at de toi uu toc do sap xep (Yeu cau M4-03)
CREATE INDEX IF NOT EXISTS idx_notes_created_at ON notes(created_at);

-- Cap quyen su dung schema public cho notes_app
GRANT USAGE ON SCHEMA public TO notes_app;

-- Cap cac quyen DML co ban tren bang notes cho notes_app (Khong cap quyen DROP, TRUNCATE)
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE notes TO notes_app;

-- Cap quyen su dung sequence (id tu tang) cho notes_app de ho co the INSERT ban ghi moi
GRANT USAGE, SELECT ON SEQUENCE notes_id_seq TO notes_app;
