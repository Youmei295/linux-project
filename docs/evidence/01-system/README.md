# Bằng chứng hệ thống — M1-01

Thư mục này lưu kết quả kiểm tra **hai VM nền** `lab-svc` và `lab-bak`. Mục tiêu là xác nhận Ubuntu, hostname, NAT + Host-only, IP tĩnh và snapshot `base-clean` theo [checklist M1-01](../../04-m1-checklist-ngay-dau.md).

Đây là hướng dẫn thu thập bằng chứng, không phải biên bản đã nghiệm thu. Chỉ ghi “đạt” khi có output thật của lệnh kiểm tra tương ứng. Các kiểm tra web/app/DB, mount dữ liệu, UFW, fail2ban, auditd, Lynis và backup/restore thuộc các mục sau.

## 1. Cách lưu

Ưu tiên file UTF-8 `.txt` hoặc `.md` với tên `YYYY-MM-DD_HHMM_<vm-hoac-host>_<noi-dung>`. Ngày giờ lấy theo `Asia/Ho_Chi_Minh`, hoặc ghi rõ múi giờ của timestamp trong output.

Mỗi biên bản cần có:

- Máy thực hiện và hostname/IP đích, ngày giờ, phiên bản script hoặc commit đang kiểm tra.
- Lệnh thực tế, output liên quan và exit code khi có thể thu thập.
- Kết quả mong đợi, kết quả thực tế, kết luận đạt/chưa đạt và giới hạn còn lại.
- Cách tạo VM: cài từ ISO hay clone đĩa đầy đủ từ VM nền đã tắt; nếu clone, ghi nguồn và các định danh đã đổi.

Lưu output trước và sau reboot thành từng phần có chú thích. Nếu có sửa lỗi, giữ kết quả lỗi cùng kết quả kiểm tra lại để thấy rõ trạng thái cuối. Ảnh chỉ bổ sung khi giúp chứng minh màn hình console hoặc trạng thái VirtualBox.

Không lưu mật khẩu, private key, password hash, cấu hình unattended đã render, VM image, snapshot hoặc OVA vào Git. Không chép output thô của `VBoxManage unattended install`, vì lệnh này có thể in thông tin đăng nhập.

## 2. Kiểm tra bắt buộc cho cả hai VM

| Nội dung | Bằng chứng cần lấy | Điều kiện đạt |
|---|---|---|
| Cấu hình VirtualBox | Phiên bản VirtualBox; `showvminfo` của từng VM | 1 vCPU, 1024 MiB RAM sau cài, VDI tối đa 20 GiB, Adapter 1 NAT, Adapter 2 cùng Host-only; ISO đã tháo, boot từ đĩa |
| Hệ điều hành và khởi động | `/etc/os-release`, `uname -m`, `cloud-init status --wait`, thời gian boot | Ubuntu 22.04 LTS amd64; quá trình cài/khởi tạo hoàn tất, không chỉ đang ở live installer |
| Hostname | `hostnamectl`, `/etc/hostname` | `lab-svc` và `lab-bak` đúng vai trò, giữ nguyên sau reboot |
| Host-only | `ip -br addr`, `netplan get` sau reboot | `lab-svc` chỉ có địa chỉ lab `.10/24`, `lab-bak` chỉ có `.11/24`; không còn IP của VM nguồn trên bản clone |
| NAT và DNS | `ip route`, `getent ahostsv4 archive.ubuntu.com`, một lần truy cập kho gói | Default route qua NIC NAT; phân giải DNS và kết nối ra ngoài thành công |
| Host tới guest | Kết quả kết nối từ Windows tới `.10` và `.11` | Cả hai guest truy cập được qua Host-only; SSH bằng khóa tới `admin`, cổng `2222` |
| Guest tới guest | Kết nối `.10` sang `.11` và chiều ngược lại khi cả hai đang chạy | Hai VM đồng thời hoạt động với IP riêng, không xung đột |
| Tính bền vững | Lặp kiểm tra hostname/IP/route/SSH sau reboot | Các thông số vẫn đúng sau khi khởi động lại từ VDI |
| Snapshot | `snapshot <vm> list --machinereadable` kèm ngày tạo/UUID | Mỗi VM có `base-clean` được tạo sau kiểm tra nền, trong trạng thái đã shutdown sạch |

Các VM có NAT riêng có thể nhận cùng địa chỉ NAT nội bộ; việc cần phân biệt là IP Host-only, MAC và các định danh guest. Nếu ICMP bị chặn, ghi rõ lý do và dùng kết nối dịch vụ thực tế làm bằng chứng; không coi một lần ping thất bại là kết luận cho mọi giao thức.

Nếu máy Windows chặn ICMP từ guest, không đổi toàn bộ firewall chỉ để có ảnh ping. Thu thập kết quả SSH từ host, kết nối hai guest và trạng thái adapter; ghi rõ giới hạn của kiểm tra guest tới host.

## 3. Kiểm tra thêm khi tạo `lab-bak` từ bản clone

Clone đĩa chỉ được thực hiện khi VM nguồn đã tắt sạch. Bản sao phải có đĩa độc lập; không trỏ VM thứ hai vào cùng VDI đang dùng bởi VM nguồn.

- Ghi UUID đĩa của hai VM từ VirtualBox và xác nhận khác nhau; mỗi VM có đĩa riêng trong thư mục của mình.
- Ghi MAC từng NIC và xác nhận không bị trùng giữa hai VM.
- So sánh `/etc/machine-id` và fingerprint public SSH host key; các giá trị phải khác nhau. Chỉ ghi fingerprint, không ghi private host key.
- Kiểm tra cấu hình cloud-init và Netplan cũ trước khi áp dụng IP `.11`. Cấu hình được giữ lại từ nguồn không được bổ sung `.10` trở lại sau reboot.
- Kiểm tra hostname `lab-bak`, IP `.11`, host key và khả năng SSH sau reboot thật, rồi mới tạo `base-clean` của bản sao.

Các định danh filesystem bên trong bản clone không thay thế UUID của đĩa VirtualBox. Ghi rõ loại UUID được so sánh để tránh kết luận sai về tính độc lập của hai VM.

## 4. Kiểm tra script và phạm vi kết luận

| Công cụ | Kiểm tra cần ghi | Phạm vi chứng minh |
|---|---|---|
| `New-LabVM.ps1` | Parse PowerShell; `-CheckOnly`; từ chối tên/path đã tồn tại; từ chối ISO sai checksum và public key không hợp lệ | Đầu vào được kiểm soát; chế độ kiểm tra không tạo hoặc khởi động VM |
| `New-LabVM.ps1` | Tạo VM mới bằng đầu vào hợp lệ; ghi cấu hình trước khi start | Script tạo đúng tài nguyên và chuẩn bị cài tự động; việc cài Ubuntu cần kết quả guest riêng |
| `00-base.sh` | `bash -n`, shellcheck; `--help`; `--dry-run` với cả hai hostname; từ chối hostname/interface sai hoặc hai NIC cùng tên | Cú pháp, lựa chọn IP và xử lý tham số |
| `00-base.sh` | Áp dụng trong guest; đọc Netplan đã gộp; chạy lại nếu cần; reboot và kiểm tra | Cấu hình chạy thật, không giữ IP cũ hoặc thêm dòng hosts trùng sau lần chạy lại |
| Mẫu autoinstall | Kiểm tra nội dung render không còn token ngoài ý muốn; xác nhận guest hoàn tất cài | Mẫu cài được tiêu thụ đúng; chỉ giữ kết luận đã lọc bí mật trong repo |

Không dùng lint thành công, `-CheckOnly` hoặc `--dry-run` để kết luận hai VM đã chạy. Không chạy lại lệnh tạo VM trên máy đã triển khai chỉ để làm test; kiểm tra nhánh từ chối ghi đè hoặc dùng kiểm thử cách ly.

## 5. Chốt nghiệm thu

Sau khi có output cho cả hai VM và snapshot, tạo một biên bản tổng hợp liệt kê file bằng chứng, các mục đạt/chưa đạt và trạng thái cuối của VM. Cập nhật [checklist](../../04-m1-checklist-ngay-dau.md) cùng lúc. Snapshot `base-clean` ở đây chỉ xác nhận M1-01; xuất OVA, thử import trên máy khác và các đầu việc bảo mật cần bằng chứng riêng.
