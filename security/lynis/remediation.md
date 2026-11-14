# M1-08 — Ba mục khắc phục từ Lynis

Người phụ trách: **Nguyễn Ngọc Tuân (M1)**. Áp dụng trên Ubuntu 22.04 của `lab-svc` và `lab-bak`. Kết quả từng máy nằm trong [baseline.txt](baseline.txt), [after.txt](after.txt) và [biên bản nghiệm thu](../../docs/evidence/02-security/2026-11-14-m1-08.md); cách chạy lại nằm trong [runbook M1-08](../../docs/13-m1-08-lynis.md).

## 1. Phạm vi khắc phục

| Finding | Trước thay đổi | Thay đổi | Cách chứng minh |
|---|---|---|---|
| `AUTH-9328` — umask mặc định | `/etc/login.defs` có `UMASK 022`; phiên admin đã đo trên cả hai VM có umask `0002`, file mới `664`, thư mục mới `775` | Đặt `UMASK 027` trong `login.defs` và cài `config/60-notes-umask.sh` vào `/etc/profile.d/` | Phiên đăng nhập admin mới: umask `0027`, file thường mới `640`, thư mục mới `750`; finding được đối chiếu trong report sau |
| `BANN-7126` — cảnh báo trên console | `/etc/issue` là banner Ubuntu mặc định, chưa có thông báo giới hạn sử dụng | Cài `config/issue` vào `/etc/issue`, owner `root:root`, mode `0644` | Đọc file, xem màn hình đăng nhập console sau reboot, đối chiếu finding trong report sau |
| `KRNL-5820` — giới hạn core file | Phiên admin đã đo trên cả hai VM: soft `0`, hard `unlimited`; user có thể nâng soft limit | Cài `config/60-notes-core.conf` vào `/etc/security/limits.d/`, đặt soft/hard `core 0` cho `*` và `root` | Phiên PAM admin mới: `ulimit -S -c` và `ulimit -H -c` đều `0`, thao tác nâng hard limit bị từ chối; đối chiếu finding trong report sau |

Đây là **ba nhóm khắc phục**, dù nhóm umask dùng hai file. Chỉ thay các file nêu trên; script triển khai lưu bản trước để phục hồi. Không tăng điểm bằng cách sửa profile Lynis hoặc bỏ qua test.

## 2. Tác dụng và giới hạn

- **Umask:** chỉ ảnh hưởng quyền mặc định khi tạo file/thư mục mới trong tiến trình áp dụng mask. Không sửa quyền file cũ và không phải cơ chế cưỡng chế: user hoặc ứng dụng có thể đặt mask khác. `/etc/profile.d/` được login shell đọc; không mặc định suy ra mọi dịch vụ systemd hay tác vụ không qua login shell đều có cùng mask. `login.defs` còn được một số công cụ tạo tài khoản và `pam_umask` sử dụng. Tham khảo [login.defs(5)](https://manpages.ubuntu.com/manpages/jammy/man5/login.defs.5.html).
- **Bàn giao ứng dụng:** M2–M4 cần đặt owner/group và mode rõ ràng khi triển khai file dùng chung. Với mask `027`, file mặc định không còn quyền cho `other`; không tự sửa toàn bộ cây ứng dụng thành world-readable để né lỗi quyền.
- **Banner:** `/etc/issue` phục vụ màn hình đăng nhập console. M1-08 chưa cấu hình SSH `Banner` và chưa sửa `/etc/issue.net`; không coi `BANN-7130` đã được giải quyết bởi thay đổi này.
- **Core limit:** `pam_limits` đặt giới hạn theo từng phiên mới; wildcard không áp dụng cho root nên có dòng `root` riêng. User thường không thể tự nâng quá hard limit, nhưng tiến trình có đặc quyền phù hợp vẫn có thể thay đổi giới hạn. Không suy ra các dịch vụ đã chạy hoặc không dùng PAM đều nhận limit này. Xem [limits.conf(5)](https://manpages.ubuntu.com/manpages/jammy/man5/limits.conf.5.html).
- **Apport vẫn giữ nguyên:** kernel của lab chuyển core dump qua pipe đến Apport. `RLIMIT_CORE` không được thực thi với cơ chế pipe, nên soft/hard `0` **không chứng minh đã tắt Apport hoặc mọi crash report**. Phép thử kiểm tra giới hạn tài nguyên của phiên, không gây crash để khẳng định dữ liệu crash bị chặn. Xem [core(5), mục Piping core dumps to a program](https://manpages.ubuntu.com/manpages/jammy/man5/core.5.html).

## 3. Cách đọc kết quả trước/sau

`baseline.txt` và `after.txt` là **bản trích đã rà soát**, không phải toàn bộ báo cáo Lynis. Mỗi bản ghi rõ máy, phiên bản, thời gian, số test, điểm hardening và các finding liên quan. Log/report đầy đủ lưu riêng trên VM tại `/var/lib/notes-lab/m108`, chỉ root đọc; không commit raw report, thông tin tài khoản, khóa hoặc cấu hình nhạy cảm.

So sánh hai lượt trên cùng máy, cùng bản Lynis và cùng checksum `/etc/lynis/default.prf`. Mỗi lượt chạy `audit system` đầy đủ, không upload, không skip test. Timer Lynis được package tạo đã tắt trong lab để tránh scan tự động chạy song song; hiện tại vận hành bằng scan thủ công.

Các lượt đo riêng trên `lab-svc` và `lab-bak` đều dùng Lynis `3.0.7`, chạy `254` test trước/sau và tăng điểm `69` → `70`. Mỗi máy giảm từ `44` xuống `41` suggestion; cả ba finding đã chọn đều không còn trong report sau reboot, warning `PKGS-7392` vẫn còn. Phiên đăng nhập mới và kiểm tra hồi quy đều đạt trên cả hai máy. Điểm Lynis không phải chứng nhận máy đã an toàn.

## 4. Các finding cần xử lý tiếp

Baseline có cảnh báo `PKGS-7392` về package và gợi ý phiên bản Lynis đã cũ. M1-08 này không xử lý toàn bộ chu kỳ cập nhật OS: cần xem package cụ thể, kiểm tra ảnh hưởng, lập cửa sổ cập nhật/reboot rồi scan lại. Giữ nguyên thông báo còn tồn tại trong bản trích sau.

Các gợi ý khác như password policy, GRUB, phân vùng riêng `/tmp`/`/var`, remote logging, sysctl và giới hạn SSH tiếp tục cần đánh giá theo nhu cầu lab. Không áp dụng hàng loạt chỉ để tăng điểm; ví dụ TCP forwarding liên quan tới phương án bastion của M1-09. Gợi ý liên quan fail2ban phải được đối chiếu với jail riêng đã có trước khi thay cấu hình chung của M2.
