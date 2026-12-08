# Hệ thống Quản lý Điểm yếu An toàn Thông tin: OpenVAS + DefectDojo

Kho mã nguồn triển khai môi trường lab cô lập cho đồ án giữa kỳ môn **Mạng thế hệ mới** (Đề tài 14 – Nhóm B: An toàn mạng, đối chiếu TCVN 11930:2017 cấp độ 2–3).

## 1. Kiến trúc hệ thống & Cấu trúc thư mục

Hệ thống gồm 3 cụm container độc lập chạy trên nền Docker Compose, kết nối qua mạng nội bộ cô lập `vuln-lab-net` (`172.28.0.0/24`):
* **Target (`target/`):** Cụm dịch vụ mẫu gồm `target-web` (Nginx `172.28.0.10`) và `target-redis` (Redis `172.28.0.11`) với hai trạng thái cấu hình: `vulnerable` (mặc định) và `hardened` (sau khi vá).
* **Scanner (`openvas/`):** Greenbone Community Edition (OpenVAS) rà quét lỗ hổng thông qua container `ospd-openvas` gắn vào mạng `vuln-lab-net` và xuất báo cáo XML.
* **Vulnerability Management (`defectdojo/`):** DefectDojo tiếp nhận báo cáo XML, khử trùng lặp (Deduplication) và theo dõi vòng đời xử lý điểm yếu.

```text
openvas-defectdojo-lab/
├── scripts/
│   ├── 01-init-network-and-certs.sh   # Tạo mạng cô lập & chứng chỉ SSL tự ký
│   ├── 02-patch-target.sh             # Vá lỗi Target (chuyển sang cấu hình Hardened)
│   └── 03-reset-vulnerable.sh         # Đưa Target về trạng thái có lỗi ban đầu
├── target/
│   ├── docker-compose.yml             # Cấu hình chạy Target mặc định (Vulnerable)
│   ├── docker-compose.hardened.yml    # File override áp dụng bản vá (Hardened)
│   ├── configs/                       # Cấu hình Nginx và Redis theo 2 trạng thái
│   └── html/                          # Dữ liệu web mẫu
├── openvas/
│   ├── docker-compose.yml             # Cấu hình gốc từ Greenbone Community
│   └── docker-compose.override.yml    # Nối bộ quét ospd-openvas vào vuln-lab-net
├── defectdojo/                        # Thư mục chứa mã nguồn DefectDojo (clone từ GitHub)
└── evidence/                          # Lưu báo cáo XML và bằng chứng đối chiếu TCVN 11930:2017

```

---

## 2. Yêu cầu môi trường

* **Hệ điều hành:** Linux (khuyến nghị Debian 12 / Ubuntu 24.04 LTS hoặc chạy qua WSL2 trên Windows).
* **Phần mềm:** Docker Engine / Docker Desktop (đã bật WSL2 Integration) và `docker compose` v2.
* **Tài nguyên tối thiểu:** ~8 GB RAM trống cho WSL2/Docker và ~25–30 GB dung lượng ổ cứng trống.
* **Công cụ phụ trợ:** `git`, `curl`, `openssl`.

*(Lưu ý cho người dùng Windows WSL2: Đặt toàn bộ thư mục dự án trong phân vùng gốc Linux như `~/openvas-defectdojo-lab`, tránh chạy trong `/mnt/c/` để đảm bảo hiệu năng cơ sở dữ liệu PostgreSQL. Khuyến nghị giới hạn `memory=8GB` trong `%USERPROFILE%\.wslconfig`.)*

---

## 3. Hướng dẫn cài đặt từ đầu

### Bước 1: Clone kho mã nguồn và cài gói phụ trợ

```bash
git clone <LINK_REPO_GITHUB_CUA_NHOM> ~/openvas-defectdojo-lab
cd ~/openvas-defectdojo-lab
sudo apt update && sudo apt install -y git curl openssl

```

### Bước 2: Khởi tạo mạng cô lập và chạy Target (Vulnerable)

Tạo mạng Docker nội bộ `--internal` (`vuln-lab-net`), sinh chứng chỉ SSL tự ký và khởi chạy 2 container mục tiêu:

```bash
chmod +x scripts/*.sh
./scripts/01-init-network-and-certs.sh
docker compose -f target/docker-compose.yml up -d

```

Kiểm chứng nhanh lỗi cấu hình trước khi quét:

```bash
# Redis phản hồi PONG không cần mật khẩu
docker run --rm --network vuln-lab-net redis:7-alpine redis-cli -h 172.28.0.11 PING

# Nginx hỗ trợ TLS 1.0 và lộ danh sách thư mục /backup/
docker run --rm --network vuln-lab-net curlimages/curl -sk --tls-max 1.0 https://172.28.0.10/backup/

```

### Bước 3: Triển khai OpenVAS và đồng bộ dữ liệu lỗ hổng (Feed)

Tải file cấu hình chính chủ của Greenbone và khởi chạy kèm file override mạng:

```bash
curl -f -L https://greenbone.github.io/docs/latest/_static/docker-compose.yml -o openvas/docker-compose.yml
docker compose -f openvas/docker-compose.yml -f openvas/docker-compose.override.yml up -d

```

Theo dõi tiến trình nạp dữ liệu NVT/SCAP/CERT (mất khoảng 15–45 phút ở lần chạy đầu tiên):

```bash
docker compose -f openvas/docker-compose.yml logs -f gvmd

```

* **Truy cập giao diện Web:** `http://127.0.0.1:9392`
* **Tài khoản mặc định:** `admin` / `admin`
* **Điều kiện sẵn sàng:** Vào **Administration → Feed Status**, chờ toàn bộ các mục (`NVT`, `SCAP`, `CERT`, `GVMD Data`) chuyển sang trạng thái **Current** trước khi tạo tác vụ quét.

### Bước 4: Triển khai DefectDojo

*(Mẹo tiết kiệm RAM: Nếu máy giới hạn 8 GB RAM, hãy tạm dừng OpenVAS bằng `docker compose -f openvas/docker-compose.yml stop` trước khi dựng DefectDojo.)*

```bash
git clone https://github.com/DefectDojo/django-DefectDojo.git defectdojo/django-DefectDojo
cd defectdojo/django-DefectDojo
docker compose pull
docker compose up -d

```

Chờ khoảng 1–2 phút để container `initializer` khởi tạo cơ sở dữ liệu xong, sau đó lấy mật khẩu quản trị:

```bash
docker compose logs initializer | grep "Admin password:"
cd ~/openvas-defectdojo-lab

```

* **Truy cập giao diện Web:** `http://localhost:8080`
* **Tài khoản mặc định:** `admin` / `<Mật khẩu lấy từ lệnh trên>`

---

## 4. Vận hành hằng ngày & Các lệnh thường dùng

| Thao tác | Lệnh thực hiện |
| --- | --- |
| **Bật lại Target** | `docker compose -f target/docker-compose.yml start` |
| **Bật lại OpenVAS** | `docker compose -f openvas/docker-compose.yml -f openvas/docker-compose.override.yml start` |
| **Tạm dừng OpenVAS** | `docker compose -f openvas/docker-compose.yml stop` |
| **Bật lại DefectDojo** | `docker compose -f defectdojo/django-DefectDojo/docker-compose.yml start` |
| **Tạm dừng DefectDojo** | `docker compose -f defectdojo/django-DefectDojo/docker-compose.yml stop` |
| **Vá lỗi Target (Demo)** | `./scripts/02-patch-target.sh` |
| **Khôi phục lỗi Target** | `./scripts/03-reset-vulnerable.sh` |

> **Cảnh báo:** Tuyệt đối **không** chạy `docker compose down -v` khi tắt lab vì cờ `-v` sẽ xóa sạch các Docker volume chứa cơ sở dữ liệu lỗ hổng đã đồng bộ của OpenVAS và dữ liệu quản lý trên DefectDojo. Mọi kịch bản rà quét chỉ thực hiện trong mạng lab cô lập `vuln-lab-net`.
