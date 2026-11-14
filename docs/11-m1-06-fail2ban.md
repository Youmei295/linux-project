# M1-06 — fail2ban cho SSH

Runbook cho Ubuntu Server 22.04 trên `lab-svc` (`192.168.56.10`) và `lab-bak` (`192.168.56.11`). M1 sở hữu jail SSH; M2 sẽ cấu hình jail web trong file riêng. Bằng chứng triển khai được ghi tại [biên bản M1-06](evidence/02-security/2026-11-13-m1-06.md); hướng dẫn này không tự xác nhận các phép thử đã đạt.

## 1. Chính sách và điều kiện

- SSH nghe cổng `2222`; admin dùng khóa, root và mật khẩu bị chặn theo [PR M1-05](https://github.com/Youmei295/linux-project/pull/15).
- UFW đang hoạt động theo [PR M1-04](https://github.com/Youmei295/linux-project/pull/13). Giữ quyền truy cập console VM khi thử ban IP quản trị.
- Jail `sshd`: `maxretry=3`, `findtime=10m`, `bantime=1h`, không tăng thời gian ban. Ngưỡng tính theo sự kiện xác thực thất bại được filter nhận diện, không phải số kết nối TCP.
- Backend `systemd` đọc journal của SSH. `publickey=any` tính cả khóa sai của user hợp lệ khi hệ thống trở về chế độ chỉ dùng khóa.
- Action tích hợp `nftables[type=multiport]` chặn TCP `2222` trong bảng riêng `inet f2b-table`, hook input priority `-1`. UFW tiếp tục quản lý các luật nền; không chép luật ban vào file UFW.

Không chạy `nft flush ruleset`: lệnh đó có thể xóa cả luật nền của UFW. Không bật `nftables.service` để nạp một bộ ruleset khác; fail2ban tự quản lý bảng ban bằng lệnh `nft`.

## 2. Cài đặt và kiểm tra cấu hình

Các lệnh dưới đây chạy trên từng VM, từ thư mục gốc repo. Luồng này dành cho VM chưa cấu hình fail2ban và chưa có jail web. Nếu đã có dịch vụ/jail khác, lưu cấu hình cùng trạng thái enabled/active trước khi thay đổi; không dừng dịch vụ chung tùy tiện.

```bash
# Chặn gói Ubuntu tự khởi động jail mặc định trong lần cài mới.
sudo systemctl mask fail2ban.service
sudo apt-get update
sudo apt-get install --no-install-recommends fail2ban python3-systemd nftables
systemctl is-active nftables.service
systemctl is-enabled nftables.service
```

Hai lệnh cuối cần cho thấy `inactive` và `disabled`; mã thoát khác 0 là bình thường với trạng thái này. Nếu đã có một dịch vụ nftables hoạt động từ trước, kiểm tra chủ sở hữu và ruleset trước khi tiếp tục, không tự dừng/xóa luật của nó.

Kiểm tra candidate trên bản sao cấu hình hệ thống, trước khi cài file thật:

```bash
candidate=$(sudo mktemp -d /var/tmp/m106-fail2ban.XXXXXXXX)
sudo cp -a /etc/fail2ban/. "$candidate/"
sudo install -o root -g root -m 0644 \
  security/fail2ban/jail.d/sshd.local "$candidate/jail.d/sshd.local"
sudo fail2ban-client -c "$candidate" -t
sudo fail2ban-client -c "$candidate" -d
```

Chỉ tiếp tục nếu kiểm tra thành công và bản dump thể hiện jail `sshd`, cổng `2222`, backend `systemd`, ngưỡng `3/600/3600` cùng action nftables. Giữ candidate để đối chiếu ngoài repo. Trước khi ghi đè một file `sshd.local` đã tồn tại, phải lưu bản gốc và xác nhận đó là cấu hình mình quản lý.

```bash
sudo test ! -e /etc/fail2ban/jail.d/sshd.local && \
sudo install -o root -g root -m 0644 \
  security/fail2ban/jail.d/sshd.local /etc/fail2ban/jail.d/sshd.local && \
sudo fail2ban-client -t && sudo systemctl unmask fail2ban.service && \
sudo systemctl enable --now fail2ban
sudo fail2ban-client ping
sudo fail2ban-client status sshd
sudo fail2ban-client get sshd maxretry
sudo fail2ban-client get sshd findtime
sudo fail2ban-client get sshd bantime
sudo fail2ban-client get sshd journalmatch
sudo fail2ban-client get sshd actions
sudo stat -c '%U:%G %a %n' /etc/fail2ban/jail.d/sshd.local
```

Kết quả mong đợi: `pong`, jail hoạt động, ngưỡng `3`, `600`, `3600`, file `root:root 644`. Nếu validate thất bại, giữ mask và sửa cấu hình trước khi khởi động. Mở một kết nối SSH admin mới bằng khóa để xác nhận truy cập. Bảng nftables có thể chưa xuất hiện trước lần ban đầu tiên vì action được tạo khi cần.

## 3. Demo ban bằng mật khẩu sai

Đây là thử nghiệm có phục hồi, thực hiện trên từng VM. Không dùng mật khẩu admin hay tắt chính sách khóa cho toàn bộ SSH.

1. Xác nhận tên user thử nghiệm chưa tồn tại. Tạo user tạm không có home, shell `/usr/sbin/nologin`, mật khẩu mạnh ngẫu nhiên không in/lưu vào log; ghi UID để cleanup chỉ xóa đúng user đã tạo.
2. Sao lưu nguyên byte `/etc/ssh/sshd_config` tại nơi root quản lý. Chuẩn bị cleanup và lên lịch bằng timer root **trước** khi sửa SSH: khôi phục file, `sshd -t`, reload SSH, gỡ ban IP demo, rồi xóa user tạm. Không để lỗi xóa user ngăn việc phục hồi SSH/gỡ ban.
3. Append một block `Match User notes-m106-probe Address 192.168.56.1` ở **cuối** main config. Chỉ trong block này đặt `PasswordAuthentication yes`, `AuthenticationMethods password`, `ForceCommand /usr/sbin/nologin`, `DisableForwarding yes`, `PermitTTY no`. Không đặt Match vào include đầu file vì phạm vi Match có thể ảnh hưởng các directive toàn cục phía sau.
4. Chạy `sshd -t` và `sshd -T -C` cho admin, root, user thử nghiệm ở đúng/sai địa chỉ nguồn. Admin/root phải giữ chính sách cũ; chỉ user và địa chỉ demo được dùng password. Sau đó mới reload SSH.
5. Khởi chạy tiến trình root cục bộ để chờ ban, lưu `fail2ban-client status sshd`, journal SSH và `nft list table inet f2b-table`. Ban có thể làm mất cả phiên SSH hiện có từ IP demo, nên không dựa vào phiên đó để lưu bằng chứng hoặc cứu hộ.
6. Từ Windows host `192.168.56.1`, mở ba kết nối riêng tới user thử nghiệm, mỗi kết nối gửi một mật khẩu sai; đặt client `PreferredAuthentications=password`, `PubkeyAuthentication=no`, `NumberOfPasswordPrompts=1`. Đối chiếu ba sự kiện `Failed password` thật và IP trong danh sách ban, rồi thử kết nối mới để chứng minh ban có tác dụng.
7. Để cleanup chạy hoặc thực hiện phục hồi qua console. Xác nhận config SSH trùng bản gốc, user tạm đã bị xóa, IP được gỡ ban, và admin đăng nhập bằng khóa ở kết nối mới thành công.

Lệnh gỡ ban thủ công tại console/root:

```bash
sudo fail2ban-client set sshd unbanip 192.168.56.1
sudo fail2ban-client status sshd
```

Việc gỡ ban để hoàn tất demo chỉ chứng minh thao tác unban; `bantime=3600` xác nhận cấu hình một giờ, không chứng minh đã chờ đủ một giờ cho ban tự hết hạn. Không giả lập dòng log để thay thế lần xác thực thất bại thật.

## 4. Kiểm tra sau reboot và rollback

Sau khi cleanup hoàn tất, reboot từng VM. Kiểm tra fail2ban `active/enabled`, jail còn ngưỡng `3/600/3600`, admin đăng nhập mới, SSH vẫn chỉ dùng khóa và UFW còn chính sách ban đầu. So sánh cấu hình UFW cùng digest runtime M1-04; bảng nftables ban độc lập phải được kiểm tra bằng `nft`, không suy ra từ `ufw status`.

Rollback lần cài mới không có jail khác:

```bash
sudo systemctl disable --now fail2ban
sudo rm -- /etc/fail2ban/jail.d/sshd.local
sudo nft list tables
sudo ufw status verbose
```

Dừng dịch vụ trước giúp action gỡ luật của nó; kiểm tra bảng ban đã được dọn. Chỉ xóa `sshd.local` rồi reload có thể kích hoạt lại jail SSH mặc định của Ubuntu với cổng khác. Nếu trước đó đã có fail2ban/jail khác, phục hồi file đã sao lưu và trạng thái dịch vụ trước thay đổi, validate rồi reload; không áp dụng lệnh disable chung. Rollback fail2ban không thay thế cleanup demo SSH.

## 5. Tham khảo

- [Ubuntu 22.04: jail.conf](https://manpages.ubuntu.com/manpages/jammy/man5/jail.conf.5.html): backend, thời gian và ngưỡng ban.
- [Fail2ban 0.11.2: filter sshd](https://github.com/fail2ban/fail2ban/blob/0.11.2/config/filter.d/sshd.conf): `publickey`, mode và journal match.
- [Fail2ban 0.11.2: action nftables](https://github.com/fail2ban/fail2ban/blob/0.11.2/config/action.d/nftables.conf): bảng riêng, priority, port và vòng đời ban/unban.
