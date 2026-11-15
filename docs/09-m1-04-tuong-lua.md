# M1-04 — Tường lửa UFW cho hai VM

Người phụ trách: **Nguyễn Ngọc Tuân (M1)**. Mục này áp dụng chính sách firewall theo vai trò trên Ubuntu 22.04, kiểm tra lưu lượng thật và giữ quyền truy cập quản trị. Tiêu chí gốc nằm tại [phân công M1-04](01-phan-cong-thanh-vien.md); thông số dịch vụ theo [contracts](contracts.md).

Script triển khai: `security/firewall/ufw/apply.sh`. Kết quả thực thi phải được ghi riêng tại [biên bản M1-04](evidence/02-security/2026-11-13-m1-04.md). Checklist trong hướng dẫn này là quy trình, không phải kết quả đã nghiệm thu.

## 1. Chính sách và lý do từng cổng

Cả hai VM dùng **deny incoming**, **deny routed**, **allow outgoing**, logging mức **low**. VM là endpoint, không phải router. Outgoing cho phép DNS, đồng bộ giờ, tải gói qua NAT và luồng backup từ máy dịch vụ. UFW hỗ trợ rule theo nguồn, đích, interface và protocol; xem [hướng dẫn firewall của Ubuntu](https://documentation.ubuntu.com/server/how-to/security/firewalls/).

Các rule cho phép bên dưới chỉ nhận **TCP trên Host-only `enp0s8`**, tới đúng địa chỉ IPv4 của VM:

| VM đích | Nguồn được phép | Đích TCP | Mục đích |
|---|---|---|---|
| `lab-svc` | `192.168.56.1/32` | `192.168.56.10:2222` | Host Windows quản trị bằng SSH key |
| `lab-svc` | `192.168.56.0/24` | `192.168.56.10:80` | Nginx nhận HTTP và chuyển hướng sang HTTPS |
| `lab-svc` | `192.168.56.0/24` | `192.168.56.10:443` | Truy cập ứng dụng, trang trạng thái và health endpoint qua HTTPS |
| `lab-bak` | `192.168.56.1/32` | `192.168.56.11:2222` | Host Windows quản trị bằng SSH key |
| `lab-bak` | `192.168.56.10/32` | `192.168.56.11:2222` | Chuẩn bị đường truyền rsync qua SSH từ `lab-svc` cho M4 |

Không mở web trên `lab-bak`. Không tạo allow inbound cho `22`, `873`, `8000` hoặc `5432`. App và PostgreSQL phải tiếp tục chỉ listen localhost theo hợp đồng; firewall là lớp bổ sung, không thay cho cấu hình bind của M3/M4.

Các rule nền M1-04 không mở đường vào qua NIC NAT `enp0s3`. Cổng 80/443 cho cả mạng Host-only phục vụ demo trên host và kiểm tra từ VM còn lại. Trong baseline M1-04, `lab-bak` không được mở kết nối SSH mới tới `lab-svc`. [M1-09](14-m1-09-bastion.md) bổ sung riêng luồng `.11 → .10:2222` cho ProxyJump; giữ nguyên các rule nền còn lại.

## 2. IPv6 và các rule nền của Ubuntu

Giữ `IPV6=yes` để UFW quản lý cả IPv6. Hợp đồng lab hiện dùng IPv4 nên không thêm allow dịch vụ IPv6; default deny incoming cũng áp dụng cho kết nối dịch vụ mới qua IPv6. Điều này cần thiết vì cấu hình Nginx trong repo có cả `listen [::]`.

Giữ rule nền do gói UFW của Ubuntu cung cấp: loopback, phản hồi của kết nối established/related và các lưu lượng điều khiển mạng như ICMP/ICMPv6, DHCP theo cấu hình mặc định. Vì vậy, "deny incoming" không có nghĩa mọi gói tin hay mọi ICMP đều bị chặn. Phải phân biệt user rules với toàn bộ ruleset; `ufw status` chỉ tóm tắt phần rule được UFW quản lý qua giao diện lệnh, còn `ufw show raw` giúp xem chuỗi đang hoạt động. Tham khảo [manpage UFW của Ubuntu 22.04](https://manpages.ubuntu.com/manpages/jammy/en/man8/ufw.8.html).

Hai file `security/firewall/ufw/before.rules` và `user.rules` trong scaffold đang rỗng: **không copy chúng vào `/etc/ufw`**. Script dùng lệnh UFW để tạo user rules và giữ các file nền của hệ điều hành.

## 3. Chuẩn bị và preflight chỉ đọc

- [ ] Đối chiếu tên VM, hostname, IP/interface và snapshot `data-ready` của M1-03.
- [ ] Có console VirtualBox để phục hồi nếu SSH mất kết nối.
- [ ] Kiểm tra một phiên SSH mới từ host `.1` tới đúng VM bằng khóa, cổng `2222`.
- [ ] Kiểm tra gói `ufw`, systemd và các công cụ script yêu cầu đã có. Nếu thiếu UFW, cài gói riêng trước khi chạy; không coi cài package là dry-run.
- [ ] Chép `apply.sh` vào guest và đối chiếu SHA-256 với bản đang review; ví dụ `/home/admin/m104-apply.sh`.

Các lệnh đọc trước khi triển khai:

```bash
date --iso-8601=seconds
hostname
ip -br address
ip route
sudo ufw status verbose
sudo ufw show added
sudo ss -ltnp
sudo grep '^IPV6=' /etc/default/ufw
```

Chọn đúng vai trò theo hostname. Ví dụ trên `lab-svc`:

```bash
sudo bash /home/admin/m104-apply.sh --role lab-svc --dry-run
```

Trên `lab-bak`, dùng `--role lab-bak`. Không có action thì script mặc định preflight/dry-run. Bước này không bật UFW, sửa rule, tạo backup hay khởi chạy timer; script dùng lock tạm `/run/notes-lab-ufw/apply.lock` trong thư mục root-only `0700` để tránh hai thao tác chạy đồng thời. "Chỉ đọc" ở đây áp dụng cho cấu hình firewall và trạng thái quản lý bền vững.

Lần áp dụng đầu chỉ chấp nhận UFW **inactive và chưa có user rules**; các file before/after IPv4/IPv6 và init hook phải khớp bản gói tại `/usr/share/ufw`. Người triển khai còn phải xem `iptables-save` và `ip6tables-save` trước lần bật đầu để xác nhận không có policy riêng của công cụ khác; script không phát hiện đầy đủ mọi firewall ngoài UFW. Nếu có cấu hình khác, dừng và đối chiếu; không `ufw reset` để ép chạy. Sau khi đã được script quản lý, cấu hình phải khớp trạng thái đã xác nhận; sai lệch cần được giải thích trước khi thay đổi.

## 4. Áp dụng và xác nhận từ phiên SSH mới

Giữ console sẵn sàng và phiên SSH hiện tại mở trong lúc áp dụng. Trên VM đã preflight đạt:

```bash
sudo bash /home/admin/m104-apply.sh --role lab-svc --apply
```

Script lưu bản sao `/etc/ufw` và `/etc/default/ufw` trong thư mục root-only `/var/lib/notes-lab/ufw/backup.XXXXXXXX`, ghi giao dịch đang chờ tại `/var/lib/notes-lab/ufw/pending`, rồi đặt timer rollback **5 phút** trước khi thay đổi firewall. Ghi lại đường dẫn backup và tên timer thực tế do script in ra.

**Ngay sau apply, mở kết nối SSH mới từ Windows** tới `admin@192.168.56.10`, cổng `2222`, bằng khóa quản trị đã có và kiểm tra host key. Với VM backup dùng `.11`. Phiên SSH cũ còn sống chưa chứng minh rule cho phép kết nối mới.

Trong phiên mới, kiểm tra nhanh rồi xác nhận trước khi hết 5 phút:

```bash
hostname
sudo ufw status verbose
sudo bash /home/admin/m104-apply.sh --role lab-svc --confirm
```

`lab-bak` dùng vai trò tương ứng. Confirm chỉ được thực hiện sau khi đã đối chiếu đúng policy và truy cập mới. Sau đó tiếp tục các phép thử chi tiết và reboot ở phần dưới; không kéo dài kiểm thử tới quá hạn rồi mới confirm.

Nếu không xác nhận kịp, timer phục hồi cấu hình đã sao lưu và trạng thái active/inactive trước giao dịch. Không reboot hoặc shutdown khi giao dịch còn pending: timer là transient, không phải cơ chế rollback bền vững qua mất điện. Sau khi reconnect, đọc trạng thái trước khi quyết định chạy lại.

## 5. Kiểm tra lưu lượng thật

Lưu timestamp, hostname, IP nguồn/đích, cổng, output và exit code. Nếu dịch vụ chưa được triển khai, có thể dùng listener TCP tạm với tên/process xác định để thử firewall. **Listener tạm chỉ chứng minh đường truyền và policy; không chứng minh Nginx, TLS, app hoặc PostgreSQL hoạt động.** Kiểm tra socket đang listen trước phép thử và dừng listener sau đó.

| Luồng thử | Kết quả cần đạt |
|---|---|
| Host `.1` → mỗi VM TCP2222, phiên mới | SSH bằng khóa thành công |
| Host `.1` → `lab-svc` TCP80/443 khi có listener | Kết nối tới listener thành công |
| Host `.1` → mỗi VM TCP8000/5432 khi có listener thử | Kết nối mới bị firewall chặn |
| Host `.1` → `lab-bak` TCP80/443 khi có listener thử | Bị chặn vì backup không phục vụ web |
| `lab-svc` `.10` → `lab-bak` `.11:2222` | Nhận banner SSH; chưa chứng minh user/key backup đã hoạt động |
| `lab-bak` `.11` → `lab-svc` `.10:2222` | Kết nối mới bị chặn bởi giới hạn nguồn |
| Mỗi VM → DNS/HTTPS qua NAT | Vẫn hoạt động |
| IPv6 tới listener thử, nếu có đường thử hợp lệ | Dịch vụ không được mở ngoài policy; ghi rõ nếu chưa thử được |

Một cổng không có listener trả lỗi/refused không đủ chứng minh firewall đang chặn. Đối với phép thử deny, kiểm tra listener cục bộ hoạt động và kết hợp timeout từ nguồn ngoài với rule/counter hoặc log block tương ứng. Không sửa firewall Windows chỉ để tạo bằng chứng.

```bash
sudo ufw status verbose
sudo ufw status numbered
sudo ufw show raw
sudo journalctl -k --since '-10 minutes' --no-pager | grep 'UFW BLOCK'
```

Logging `low` có giới hạn tần suất, không đảm bảo một dòng cho từng gói tin. Log dùng kernel facility; `/var/log/ufw.log` chỉ có khi hệ thống cấu hình rsyslog tương ứng. Xem [mục logging trong manpage UFW](https://manpages.ubuntu.com/manpages/jammy/en/man8/ufw.8.html).

## 6. Chạy lại, reboot và snapshot

- [ ] Sau confirm, lưu SHA-256 các file policy/trạng thái do script quản lý và danh sách rule.
- [ ] Chạy lại cùng `--role ... --apply`; cấu hình khớp thì không nhân đôi rule và không tạo giao dịch mới.
- [ ] Nếu có drift, script phải từ chối; không tự ghi đè thay đổi không rõ nguồn. Chỉ ghi nghiệm thu nhánh này khi đã thử và phục hồi có kiểm soát.
- [ ] Xác nhận không còn giao dịch pending/timer rollback trước reboot.
- [ ] Ghi boot ID, reboot từng guest rồi mở SSH mới từ host.
- [ ] Đối chiếu UFW active, default policy, logging, IPv6, số lượng/nội dung rule và các phép thử liên quan sau reboot.
- [ ] Kiểm tra mount của M1-03, dịch vụ nền và không còn listener thử.
- [ ] Shutdown sạch, tạo snapshot `firewall-ready`, lưu UUID/thời gian và giữ các snapshot cũ.

Fingerprint runtime bao gồm các bảng IPv4/IPv6 và bỏ qua bộ đếm gói. Thay đổi hợp lệ ở mục sau, chẳng hạn fail2ban M1-06 thêm chain, cũng sẽ làm script từ chối chạy lại. Khi đó cần phối hợp cập nhật quy trình quản lý trạng thái; không xóa marker hoặc ghi đè fingerprint để bỏ qua sai lệch chưa được kiểm tra.

UFW có thể hiển thị `disabled (routed)` khi IP forwarding đang tắt dù `DEFAULT_FORWARD_POLICY="DROP"` và policy kernel FORWARD là DROP. Đây là VM endpoint; đối chiếu thêm `sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding` và `iptables -S FORWARD`, không tự bật routing chỉ để đổi dòng hiển thị.

## 7. Rollback và phục hồi thủ công

Trong giao dịch đang pending, có thể yêu cầu phục hồi ngay qua SSH còn hoạt động hoặc console VirtualBox:

```bash
sudo bash /home/admin/m104-apply.sh --role lab-svc --rollback
```

Dùng `--role lab-bak` trên máy backup. Lệnh phục hồi bản sao của giao dịch pending; không coi đây là lệnh hoàn tác tùy ý mọi lần thay đổi trong quá khứ. Khi hết hạn mà chưa confirm, timer gọi cùng đường phục hồi.

Nếu SSH mất, vào **console đúng VM**, đăng nhập `admin`, dùng sudo và kiểm tra trạng thái pending/timer. Trước hết thử `--rollback`; kiểm tra `ufw status verbose` rồi kết nối SSH mới. Không xóa pending hoặc backup để bỏ qua lỗi.

Nếu đường rollback báo lỗi, ghi lại lỗi và kiểm tra backup đã được script in ra. Biện pháp mở lại quyền quản trị khẩn cấp qua console là `sudo ufw disable`; sau đó đối chiếu và phục hồi `/etc/ufw`, `/etc/default/ufw` từ **đúng backup của VM/giao dịch**, cùng trạng thái active/inactive trước đó. Đây là thao tác phục hồi thủ công, không tự chứng minh policy M1-04 đạt. Chạy lại preflight và toàn bộ nghiệm thu sau khi xử lý; không chép hai file scaffold rỗng vào guest.

## 8. Bàn giao và ranh giới mục này

M2 nhận đường vào IPv4 TCP80/443 của `lab-svc`; M3/M4 giữ app/DB trên localhost. M4 dùng **rsync qua SSH cổng 2222** từ `.10` sang `.11`, ví dụ tùy chọn transport `-e 'ssh -p 2222'`, với key/user/quyền thư mục được cấp ở phần backup. Không cần mở daemon rsync TCP873. Policy này chỉ chuẩn bị kết nối, chưa nghiệm thu gửi/khôi phục dữ liệu.

M5 kiểm tra service/port tại máy dịch vụ bằng `systemctl`, `ss` và health endpoint qua Nginx; chưa có yêu cầu mở cổng monitoring riêng. Log firewall nằm trong kernel journal, hoặc `ufw.log` nếu rsyslog được cấu hình.

M1-04 không sửa SSH daemon, không cài fail2ban/auditd/Lynis, không triển khai bastion và không thay thế M1-05. Mọi ảnh/log được đưa vào Git phải loại bỏ mật khẩu, private key, token; raw log và bản sao cấu hình giữ ngoài repo.

Sau khi bổ sung rule M1-09, kiểm tra digest của script M1-04 sẽ từ chối thay đổi ngoài baseline. Đây là cơ chế bảo vệ trạng thái lịch sử; không xóa marker `managed` hoặc sửa fingerprint để vượt qua. Quản lý phần bổ sung và hoàn tác theo runbook M1-09; UFW có thể thay cả file `*.old`, nên xóa rule chưa tự bảo đảm mọi digest lịch sử khớp lại.
