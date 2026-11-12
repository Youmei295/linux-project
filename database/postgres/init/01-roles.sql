-- Xoa database va role neu da ton tai (dung de reset lab)
DROP DATABASE IF EXISTS notesdb;
DROP ROLE IF EXISTS notes_app;

-- Tao role notes_app, KHONG CO quyen superuser, createdb hay createrole (Yeu cau M4-02)
CREATE ROLE notes_app WITH LOGIN PASSWORD 'CHANGE_ME' NOSUPERUSER NOCREATEDB NOCREATEROLE;

-- Tao database notesdb
CREATE DATABASE notesdb;

-- Thu hoi tat ca quyen mac dinh cua cac user khac (PUBLIC) tren notesdb
REVOKE ALL ON DATABASE notesdb FROM PUBLIC;

-- Chi cap quyen ket noi (CONNECT) cho notes_app vao database notesdb
GRANT CONNECT ON DATABASE notesdb TO notes_app;
