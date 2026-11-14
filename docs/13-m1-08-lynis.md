# M1-08 — Lynis trước và sau gia cố

Người phụ trách: **Nguyễn Ngọc Tuân (M1)**. Thực hiện riêng trên `lab-svc` (`192.168.56.10`) và `lab-bak` (`192.168.56.11`), Ubuntu 22.04. Đầu ra là [baseline](../security/lynis/baseline.txt), [kết quả sau](../security/lynis/after.txt), [bảng ba mục khắc phục](../security/lynis/remediation.md) và [bằng chứng nghiệm thu](evidence/02-security/2026-11-14-m1-08.md).

## 1. Điều kiện và nguyên tắc so sánh

- Có SSH key của `admin`, sudo yêu cầu mật khẩu, console VirtualBox và snapshot trước thay đổi.
- SSH, UFW, fail2ban, auditd và mount `/srv` đã được kiểm tra; ghi nhận trạng thái trước để đối chiếu sau.
- Dùng cùng package Lynis, cùng profile, cùng lệnh scan giữa baseline/after trên mỗi máy. Không thêm `skip-test`, tắt plugin hoặc thay profile để tăng điểm.
- Không chạy đồng thời hai lượt Lynis trên cùng VM; giữ raw report ở thư mục chỉ root truy cập và chỉ commit phần đã rà soát.

Lynis là công cụ tìm điểm cần cải thiện cấu hình, không tự chứng minh hệ thống không còn lỗ hổng. Chạy với root giúp kiểm tra được nhiều thông tin hơn. Xem [lynis(8) của Ubuntu 22.04](https://manpages.ubuntu.com/manpages/jammy/man8/lynis.8.html).

## 2. Cài và lấy baseline

Trên từng guest, cài package từ Ubuntu rồi kiểm tra phiên bản:

```bash
sudo apt-get update
sudo apt-get install --no-install-recommends lynis
lynis show version
sudo systemctl disable --now lynis.timer
sudo install -d -o root -g root -m 0700 /var/lib/notes-lab/m108
sha256sum /etc/lynis/default.prf
```

Lab dùng Lynis `3.0.7-1`. Timer theo ngày do package cung cấp được tắt để dành lượt scan thủ công có thời điểm rõ ràng; đây không phải lịch giám sát định kỳ. Kiểm tra không có `lynis.service`/tiến trình audit khác đang chạy trước khi tiếp tục. Mặc định lab không upload report; không dùng `--upload` hoặc `upload-only`.

Chạy trong một root shell với umask riêng, lưu ba đầu ra tách biệt. Không ghi đè baseline đã có:

```bash
sudo -i
umask 077
dest=/var/lib/notes-lab/m108
test ! -e "$dest/baseline.dat" || exit 1
date -Is
hostname
lynis audit system --cronjob --no-colors \
  --logfile "$dest/baseline.log" \
  --report-file "$dest/baseline.dat" \
  >"$dest/baseline.console" 2>&1
scan_rc=$?
printf 'Lynis exit=%s\n' "$scan_rc"
date -Is
sha256sum "$dest/baseline.log" "$dest/baseline.dat" "$dest/baseline.console"
exit
```

Chỉ tiếp tục khi scan hoàn tất thành công. `--cronjob` cho phép chạy không tương tác; log chứa chi tiết test, report `.dat` chứa kết quả máy có thể đọc. Xem riêng các trường `lynis_version`, `report_datetime_start`, `report_datetime_end`, `lynis_tests_done`, `hardening_index`, `warning[]` và `suggestion[]`; rà soát nội dung trước khi chép sang evidence công khai.

## 3. Áp dụng ba mục khắc phục

Các asset nằm trong `security/lynis/config/`:

| File đích | Cấu hình |
|---|---|
| `/etc/login.defs` | Sửa duy nhất giá trị `UMASK` thành `027` |
| `/etc/profile.d/60-notes-umask.sh` | Đặt `umask 027` cho login shell đọc `/etc/profile` |
| `/etc/issue` | Thông báo hệ thống chỉ dành cho người được phép, có thể bị giám sát |
| `/etc/security/limits.d/60-notes-core.conf` | Soft/hard `core 0` cho user thường và root |

Dùng `security/lynis/apply.sh`, không có tham số, để kiểm tra điều kiện, lưu bản cũ riêng rồi áp dụng. Giữ nguyên cây thư mục script/config khi chép sang guest. Từ thư mục gốc repo trên guest:

```bash
sudo bash security/lynis/apply.sh
```

Script chỉ chấp nhận đúng một dòng `UMASK 022` hoặc `027`, banner Ubuntu 22.04 hoặc nội dung đích; từ chối symlink và fragment quản lý đã có nhưng khác nội dung đích. Bản cũ được lưu bằng `cp -a --parents` trong `/var/backups/notes-lynis.XXXXXXXX`, mode thư mục `0700`; `absent.before` ghi các file chưa tồn tại. Ghi lại đường dẫn `Backup:` của từng máy. Chạy lại khi file và ownership đã đúng sẽ báo `NO CHANGE`.

Script không có dry-run hay rollback tự động. Nếu apply dừng giữa chừng, dùng backup đã in để đối chiếu và phục hồi bốn file theo bước 6; không chạy tiếp scan sau như thể apply đã hoàn tất. Không đưa backup vào repo.

Đọc phần giới hạn trong [remediation.md](../security/lynis/remediation.md): umask không sửa quyền file cũ; giới hạn core áp dụng qua PAM cho phiên mới và không vô hiệu hóa pipe Apport; banner console không phải SSH banner. Thay đổi này không sửa PAM, sysctl hoặc policy SSH.

## 4. Kiểm tra phiên mới và reboot

Mở **phiên SSH admin mới bằng khóa** rồi dùng login shell. Trong shell đó, không chạy các lệnh thử dưới sudo:

```bash
umask
ulimit -S -c
ulimit -H -c
if (ulimit -H -c unlimited) 2>/dev/null; then
  echo 'FAIL: admin nâng được hard core limit'
else
  echo 'PASS: admin không nâng được hard core limit'
fi
probe=$(mktemp -d)
touch "$probe/file"
mkdir "$probe/dir"
stat -c '%a %n' "$probe/file" "$probe/dir"
rm -- "$probe/file"
rmdir -- "$probe/dir" "$probe"
```

Kỳ vọng umask `0027`, soft/hard core đều `0`, nâng hard limit thất bại, file mới `640`, thư mục mới `750`. Thư mục do `mktemp` tạo có mode riêng nên chỉ đo hai đối tượng bên trong. User có thể thay umask sau đăng nhập; phép thử này xác nhận mặc định của phiên mới.

Đọc `/etc/issue` và kiểm tra banner bằng console. Ghi boot ID qua `/proc/sys/kernel/random/boot_id`, reboot, đăng nhập mới rồi lặp lại các phép thử. Xác nhận sudo vẫn yêu cầu mật khẩu, khóa SSH vẫn đăng nhập được, UFW/fail2ban/auditd còn hoạt động, audit identity rules còn nạp và các mount `/srv` còn đúng. Không thử mật khẩu SSH sai liên tiếp khi fail2ban đang bật.

## 5. Scan sau và lưu bằng chứng

Chạy lại đúng lệnh scan ở bước 2, đổi ba tên `baseline.*` thành `after.*` và kiểm tra `after.dat` chưa tồn tại. Ghi lại version, checksum profile, thời gian, số test, điểm và ba finding `AUTH-9328`, `BANN-7126`, `KRNL-5820`. So sánh trên cùng VM; giữ cả cảnh báo/gợi ý còn lại. Exit `0` nghĩa là lượt chạy hoàn tất, không có nghĩa mọi finding đã được khắc phục.

Lưu raw output trong `/var/lib/notes-lab/m108`; bản trích ở `security/lynis/{baseline,after}.txt` phải nói rõ là trích chọn. Lưu ảnh console/kết quả và biên bản nghiệm thu dưới `docs/evidence/02-security/`. Sau kiểm tra reboot và đối chiếu cấu hình các mục trước, shutdown sạch rồi tạo snapshot mới, giữ snapshot trước để phục hồi.

## 6. Phục hồi

Phục hồi thủ công bằng đúng đường dẫn `Backup:` trên VM hiện tại; script không có subcommand rollback. Kiểm tra từng file live trước khi phục hồi, kể cả khi apply mới chạy được một phần: file phải còn đúng bản gốc đã lưu, còn vắng mặt như `absent.before`, hoặc khớp asset dự kiến trong `config/`. Với `login.defs`, chấp nhận bản gốc hoặc bản chỉ đổi dòng `UMASK`. Chỉ phục hồi các file đã thay đổi; nếu có khác biệt ngoài các trạng thái này, dừng ghi đè và đối chiếu qua console.

Trong root shell, đặt `backup` thành đường dẫn thực tế đã ghi rồi kiểm tra bản cũ trước khi chép:

```bash
sudo -i
backup=/var/backups/notes-lynis.REPLACE_WITH_RECORDED_ID
test -f "$backup/etc/login.defs" && test -f "$backup/etc/issue" || exit 1
diff -u "$backup/etc/login.defs" /etc/login.defs
cp -a -- "$backup/etc/login.defs" /etc/login.defs
cp -a -- "$backup/etc/issue" /etc/issue
```

Với **từng** fragment `/etc/profile.d/60-notes-umask.sh` và `/etc/security/limits.d/60-notes-core.conf`: nếu có bản cũ tương ứng trong `$backup/etc/...`, dùng `cp -a` phục hồi riêng file đó. Nếu đường dẫn nằm trong `absent.before` và file live vẫn khớp asset vừa triển khai, xóa đúng fragment đó. Không xóa thư mục cha hoặc phục hồi hàng loạt toàn bộ `/etc`. Thoát root shell khi xong.

Mở phiên mới để xác nhận lại umask/core limit sau rollback; phiên đang chạy không tự nhận cấu hình mới hoặc cũ. Nếu cần quay lại toàn bộ trạng thái máy, dùng snapshot trước M1-08 và lưu riêng dữ liệu cần giữ trước khi restore. Không coi snapshot là cách đồng bộ thay đổi của các thành viên khác.
