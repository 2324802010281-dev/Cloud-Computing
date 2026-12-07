# Dịch vụ Lưu trữ Đám mây Cá nhân (Nextcloud + Garage S3) trên Hạ tầng Ảo hóa Hyper-V

Kho cấu hình và kịch bản triển khai **Đồ án Kết thúc Học phần Điện toán đám mây (2+1)** — Viện Công nghệ Số, Trường Đại học Thủ Dầu Một (TDMU).

- **Mô hình dịch vụ:** SaaS (*Lưu trữ & chia sẻ tệp đám mây Nextcloud*) vận hành trên hạ tầng IaaS tự dựng (*Microsoft Hyper-V Server Core + Garage Object Storage chuẩn S3*).
- **Địa chỉ truy cập dịch vụ:** `https://cloud.ngtloc281.id.vn`
- **Trang giám sát trạng thái (Status Page):** `https://status.ngtloc281.id.vn`
- **Cam kết chất lượng dịch vụ (SLO):** Uptime ≥ 99,5%/tháng, thời gian phản hồi HTTP < 1000 ms.

> **Lưu ý bảo mật:** Kho mã nguồn này **không chứa bất kỳ mật khẩu, khóa bí mật, token hay khóa SSH riêng tư nào**. Toàn bộ cấu hình nhạy cảm đều được lưu dưới dạng tệp mẫu (`*.example`) và bị chặn đẩy lên Git thông qua `.gitignore`.

---

## 1. Kiến trúc hệ thống & Quy hoạch mạng

Hệ thống triển khai trên máy chủ ảo hóa **Hyper-V Server Core** (`192.168.187.200`) với **2 vùng mạng ảo tách biệt**:
- **`Network` (External vSwitch – `192.168.187.0/24`)**: kết nối Internet đi ra ngoài (Cloudflare Tunnel, cập nhật gói, Tailscale).
- **`DataNet` (Private vSwitch – `10.10.20.0/24`)**: mạng nội bộ cô lập hoàn toàn cho lưu lượng S3 (`3900/TCP`) và sao lưu `rsync/SSH` giữa 2 máy ảo.

| Thành phần / Máy ảo | Hệ điều hành | Tài nguyên | `eth0` (External) | `eth1` (DataNet Private) | `tailscale0` (VPN) | Vai trò chính |
|---|---|---|---|---|---|---|
| `HYPERV-CORE` | Hyper-V Server Core | Host ảo hóa | `192.168.187.200/24` | — | — | Hypervisor loại 1, Tường lửa Lớp 1 |
| `app-2324802010281` | Ubuntu Server 24.04 LTS | 2 vCPU, ~3,2 GB RAM, 20 GB Disk | `192.168.187.210/24` | `10.10.20.10/24` | `100.118.167.58/32` | Nextcloud `34.0.6`, PostgreSQL 16, Redis 7, Uptime Kuma, `cloudflared`, Fail2ban |
| `data-2324802010281` | Ubuntu Server 24.04 LTS | 2 vCPU, ~1,3 GB RAM, 20 GB OS + **70 GB Data (`/srv/garage`)** | `192.168.187.220/24` | `10.10.20.20/24` | `100.70.251.72/32` | Garage S3 `v2.3.0` (`bucket: nextcloud`, quota `60 GiB`), kho lưu bản sao lưu `/srv/garage/backups` |

---

## 2. Cấu trúc thư mục `SOURCES`

```text
SOURCES/
├── .gitignore                                 # Chặn tuyệt đối .env, garage.toml, config.php, token, key, backup
├── README.md                                  # Hướng dẫn dựng lại toàn bộ hệ thống từ đầu
├── hyperv/
│   └── hyperv-audit.ps1                       # Script kiểm tra vSwitch, VM, NIC, Checkpoint & Firewall Lớp 1
├── tailscale/
│   └── acl.hujson.example                     # Mẫu luật ACL phân quyền truy cập VPN Tailscale
├── app/
│   ├── nextcloud/
│   │   ├── compose.yaml                       # Docker Compose: Nextcloud + PostgreSQL 16 + Redis 7
│   │   ├── .env.example                       # Mẫu biến môi trường (đã ẩn toàn bộ mật khẩu & khóa S3)
│   │   └── config.php.example                 # Mẫu cấu hình Nextcloud (S3, Redis, 2FA admin, Trusted Domains)
│   ├── uptime-kuma/
│   │   └── compose.yaml                       # Docker Compose: Uptime Kuma giám sát & cảnh báo Telegram
│   ├── cloudflare/
│   │   └── tunnel-routes.yml.example          # Mẫu tuyến định tuyến Cloudflare Tunnel (cloud/drive/status)
│   ├── network/
│   │   └── 01-static-net.yaml                 # Netplan IP tĩnh 2 card mạng trên app-2324802010281
│   ├── security/
│   │   ├── 01-hardening.conf                  # Cứng hóa OpenSSH (chỉ dùng khóa Ed25519, cấm root & mật khẩu)
│   │   ├── setup-ufw.sh                       # Luật tường lửa Lớp 2 (UFW) trên app
│   │   ├── fail2ban-jail.local                # Fail2ban bảo vệ sshd (maxretry=3) và nextcloud (maxretry=5)
│   │   ├── fail2ban-filter-nextcloud.conf     # Bộ lọc nhận diện đăng nhập sai từ nextcloud.log
│   │   └── 20auto-upgrades                    # Bật tự động cập nhật bản vá bảo mật hằng ngày
│   └── scripts/
│       ├── backup-to-data.sh                  # Script dump PostgreSQL + config & rsync sang data qua DataNet
│       ├── crontab.example                    # Lịch cron tự động chạy lúc 02:30 hằng ngày
│       └── restore-test-db.sh                 # Script kiểm thử khôi phục an toàn vào DB tạm nc_restore_test
└── data/
    ├── garage/
    │   ├── compose.yaml                       # Docker Compose: Garage S3 v2.3.0 (network_mode: host)
    │   └── garage.toml.example                # Mẫu cấu hình Garage (đã ẩn rpc_secret, admin/metrics token)
    ├── network/
    │   └── 01-static-net.yaml                 # Netplan IP tĩnh 2 card mạng trên data-2324802010281
    └── security/
        ├── 01-hardening.conf                  # Cứng hóa OpenSSH trên data
        ├── setup-ufw.sh                       # Luật tường lửa Lớp 2 (UFW) trên data
        └── fail2ban-jail.local                # Fail2ban bảo vệ sshd trên data
```

---

## 3. Hướng dẫn dựng lại toàn bộ hệ thống từ đầu

### Bước 1: Chuẩn bị tầng ảo hóa Hyper-V và 2 máy ảo Ubuntu 24.04
1. Trên **Hyper-V Core**, tạo 2 Virtual Switch: `Network` (*External*) và `DataNet` (*Private*).
2. Tạo 2 máy ảo Gen 2 (`app-2324802010281` và `data-2324802010281`), mỗi máy gắn 2 card mạng (`Network` + `DataNet`); riêng `data-2324802010281` gắn thêm 1 ổ đĩa dữ liệu **70 GB** (`/dev/sdb`), định dạng `ext4` và gắn cố định vào `/srv/garage` qua `/etc/fstab`.
3. Chạy [hyperv/hyperv-audit.ps1](hyperv/hyperv-audit.ps1) trên `HYPERV-CORE` để xác nhận hạ tầng và Tường lửa Lớp 1 (`DefaultInboundAction = Block`).
4. Áp dụng cấu hình IP tĩnh Netplan trên từng VM (`sudo cp ... /etc/netplan/01-static-net.yaml && sudo chmod 600 /etc/netplan/01-static-net.yaml && sudo netplan apply`) và kiểm tra thông mạng `ping -c 3 10.10.20.20` từ `app`.
5. Cài đặt **Docker Engine + Docker Compose Plugin** và **Tailscale** trên cả 2 VM; tạo tài khoản quản trị nhóm `sudo`, bật `unattended-upgrades`.

### Bước 2: Triển khai Garage S3 Object Storage trên `data-2324802010281`
```bash
mkdir -p ~/garage /srv/garage/{meta,data,backups}
cp data/garage/compose.yaml ~/garage/
cp data/garage/garage.toml.example ~/garage/garage.toml

# Sinh khóa bí mật ngẫu nhiên và thay vào ~/garage/garage.toml:
openssl rand -hex 32     # -> rpc_secret
openssl rand -base64 32  # -> admin_token và metrics_token
chmod 600 ~/garage/garage.toml

cd ~/garage && docker compose up -d
```
Khởi tạo layout, tạo bucket `nextcloud` (hạn mức `60G`) và cấp khóa S3 cho Nextcloud:
```bash
NODE_ID=$(docker exec garaged /garage node id -q | cut -d'@' -f1)
docker exec garaged /garage layout assign -z dc1 -c 60G "$NODE_ID"
docker exec garaged /garage layout apply --version 1

docker exec garaged /garage bucket create nextcloud
docker exec garaged /garage bucket website --deny nextcloud
docker exec garaged /garage bucket set-quotas --max-size 60G nextcloud
docker exec garaged /garage key create nextcloud-key
docker exec garaged /garage bucket allow --read --write --owner nextcloud --key nextcloud-key
```
*(Ghi lại `Key ID` và `Secret key` trả về để điền vào tệp `.env` ở Bước 3.)*

### Bước 3: Triển khai Nextcloud Stack trên `app-2324802010281`
```bash
mkdir -p ~/nextcloud
cp app/nextcloud/compose.yaml ~/nextcloud/
cp app/nextcloud/.env.example ~/nextcloud/.env
nano ~/nextcloud/.env   # Điền DB_PASS, NC_ADMIN_PASS, S3_KEY, S3_SECRET thật
chmod 640 ~/nextcloud/.env

cd ~/nextcloud && docker compose up -d
```
Sau khi container khởi động ổn định (`docker compose ps`), kiểm tra kết nối S3 và bật 2FA bắt buộc cho nhóm `admin`:
```bash
docker compose exec -u www-data app php occ -V
docker compose exec -u www-data app php occ config:system:set trusted_domains 3 --value="cloud.ngtloc281.id.vn"
docker compose exec -u www-data app php occ twofactorauth:enforce --on --group=admin
```
Tạo 10+ tài khoản người dùng (`sv-a1..a5` nhóm `nhom-a` quota `2 GB`, `sv-b1..b5` nhóm `nhom-b` quota `1 GB`) và tài khoản dùng thử `giangvien` (quota `500 MB`).

### Bước 4: Đưa dịch vụ ra Internet (Cloudflare Tunnel) & VPN quản trị (Tailscale)
1. **Cloudflare Zero Trust → Networks → Tunnels:** tạo tunnel `nextcloud-app01`, chạy lệnh `sudo cloudflared service install <TUNNEL_TOKEN>` trên `app-2324802010281` và khai báo 2 Public Hostname theo [app/cloudflare/tunnel-routes.yml.example](app/cloudflare/tunnel-routes.yml.example):
   - `cloud.ngtloc281.id.vn` → `http://127.0.0.1:8080`
   - `status.ngtloc281.id.vn` → `http://127.0.0.1:3001`
2. **Tailscale Admin Console:** gắn tag `tag:app`, `tag:storage`, tắt *Key Expiry* và áp dụng luật phân quyền tham khảo tại [tailscale/acl.hujson.example](tailscale/acl.hujson.example).

### Bước 5: Áp dụng Tường lửa Lớp 2 (UFW), Cứng hóa SSH và Fail2ban
Thực hiện trên **cả 2 máy ảo** (kiểm tra đã đăng nhập được bằng khóa SSH Ed25519 qua Tailscale trước khi tắt mật khẩu!):
```bash
# 1. Cứng hóa SSH
sudo cp 01-hardening.conf /etc/ssh/sshd_config.d/01-hardening.conf
sudo sshd -t && sudo systemctl reload ssh

# 2. Bật UFW tường lửa Lớp 2
bash setup-ufw.sh

# 3. Cấu hình Fail2ban (trên app copy thêm fail2ban-filter-nextcloud.conf)
sudo cp fail2ban-jail.local /etc/fail2ban/jail.local
# (Chỉ trên app): sudo cp fail2ban-filter-nextcloud.conf /etc/fail2ban/filter.d/nextcloud.conf
sudo systemctl enable --now fail2ban && sudo systemctl restart fail2ban
sudo fail2ban-client status
```

### Bước 6: Giám sát Uptime Kuma, Cảnh báo Telegram và Sao lưu tự động
1. **Uptime Kuma (trên `app-2324802010281`):**
   ```bash
   mkdir -p ~/uptime-kuma
   cp app/uptime-kuma/compose.yaml ~/uptime-kuma/
   cd ~/uptime-kuma && docker compose up -d
   ```
   Cấu hình 2 monitor (**Nextcloud Web `https://cloud.ngtloc281.id.vn`** và **Garage S3 Storage TCP `10.10.20.20:3900`**), thiết lập kênh thông báo **Telegram Bot** và xuất Status Page tại `https://status.ngtloc281.id.vn`.
2. **Sao lưu tự động hằng ngày & Kiểm thử khôi phục:**
   ```bash
   mkdir -p ~/scripts
   cp app/scripts/backup-to-data.sh app/scripts/restore-test-db.sh ~/scripts/
   chmod +x ~/scripts/*.sh

   # Tạo cặp khóa SSH chuyên biệt cho backup (không passphrase) và copy khóa công khai sang data (10.10.20.20)
   ssh-keygen -t ed25519 -N "" -f ~/.ssh/backup_ed25519
   ssh-copy-id -i ~/.ssh/backup_ed25519.pub sv2324802010281@10.10.20.20

   # Cài đặt lịch cron chạy 02:30 mỗi ngày
   (crontab -l 2>/dev/null; grep -v '^#' app/scripts/crontab.example) | crontab -

   # Chạy thử sao lưu và kiểm thử khôi phục vào CSDL tạm nc_restore_test (TC06)
   ~/scripts/backup-to-data.sh
   ~/scripts/restore-test-db.sh
   ```

---

## 4. Danh sách kiểm tra bảo mật trước khi đẩy lên GitHub

- [x] Không tồn tại `.env`, `garage.toml`, `config.php`, `/etc/cloudflared/token` hay khóa riêng tư SSH trong thư mục `SOURCES`.
- [x] Mọi tệp `.example` đã thay toàn bộ mật khẩu, salt, token, S3 secret key bằng placeholder `<CHANGE_ME_...>` / `<GENERATE_WITH_...>`.
- [x] Đã thiết lập `.gitignore` chặn commit nhầm bí mật và dữ liệu runtime.
- [x] Toàn bộ mật khẩu dịch vụ công khai đặt mạnh, tách biệt hoàn toàn với tài khoản nội bộ; bật 2FA cho nhóm `admin`.
