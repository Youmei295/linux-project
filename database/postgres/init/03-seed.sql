-- Chuyen context sang database ung dung de thao tac
\c notesdb;

-- Xoa du lieu cu, reset ID de tranh trung lap khi chay lai
TRUNCATE TABLE notes RESTART IDENTITY;

-- Khoi tao du lieu mau phuc vu kiem thu API (GET)
INSERT INTO notes (title, body) VALUES
('Ghi chu so 1', 'Day la du lieu mau de M3 test API GET nhanh chong.'),
('Chot ha tang VM', 'Ca nhom thong nhat la dung oracle virtual box voi ubuntu server 22.04.05'),
('Nhiem vu document', 'Moi nguoi sau khi hoan thanh viec trong block thi viet lai doc giai thich roi gui de tong hop');
