-- Ket noi vao database notesdb
\c notesdb;

-- Chen du lieu mau vao bang notes
INSERT INTO notes (title, body) VALUES
('Ghi chu so 1', 'Day la du lieu mau de M3 test API GET nhanh chong.'),
('Chot ha tang VM', 'Ca nhom thong nhat la dung oracle virtual box voi ubuntu server 22.04.05'),
('Nhiem vu document', 'Moi nguoi sau khi hoan thanh viec trong block thi viet lai doc giai thich roi gui de tong hop');
