# KMITL Auto-Login for Linux Server

สคริปต์ Bash + `systemd` สำหรับทำ Auto-Login เครือข่าย KMITL บนเครื่อง Linux Server โดยพอร์ตการทำงานทั้งหมดมาจาก [Doonminus2/Auto-Login-KMITL-Mikrotik-routerOS-6](https://github.com/Doonminus2/Auto-Login-KMITL-Mikrotik-routerOS-6)

## ความสามารถ
- **Auto-detect Interface / IP / MAC**: ตรวจจับ network interface, IPv4 และ MAC address อัตโนมัติ (หรือกำหนดเองได้ในไฟล์ config)
- **URL-safe encoding**: ส่งข้อมูลด้วย `curl --data-urlencode` รองรับรหัสผ่านที่มีอักขระพิเศษ (`&`, `+`, `#`, `%` ฯลฯ)
- **Auto-Start & Auto-Restart**: รันอัตโนมัติเมื่อเปิดเครื่องผ่าน `systemd`
- **Heartbeat ทุก 1 นาที**: ตรวจสอบการเชื่อมต่อด้วย `generate_204` และส่ง heartbeat ไปที่ `nani.csc.kmitl.ac.th` (ถ้า endpoint heartbeat ล่มแต่เน็ตยังใช้ได้ จะไม่สั่ง login ซ้ำ)
- **Session Check ทุก 9 ชั่วโมง**: ตรวจสอบซ้ำเมื่อครบ 9 ชั่วโมงและ login ใหม่หากหลุด
- **ปลอดภัยกว่า**: แยกรหัสผ่านไว้ที่ `/etc/kmitl-autologin.env` พร้อมสิทธิ์ `chmod 600` (อ่านได้เฉพาะ root)

## วิธีติดตั้งบนเครื่อง Server

1. คัดลอกโฟลเดอร์นี้ไปที่เครื่อง Server (เช่นผ่าน `scp`):
   ```bash
   scp -r kmitl-auto-login-linux user@server-ip:~/
   ```

2. เข้าไปรันตัวติดตั้งบน Server:
   ```bash
   cd ~/kmitl-auto-login-linux
   sudo bash install.sh
   ```
   ระบบจะถาม Username (ไม่ต้องใส่ `@kmitl.ac.th`), Password, Interface และ IP (กด Enter ข้ามเพื่อให้ดึงอัตโนมัติได้)

## คำสั่งใช้งานและตรวจสอบ

```bash
# ดูสถานะ service
sudo systemctl status kmitl-autologin

# ดู log แบบ real-time
sudo journalctl -u kmitl-autologin -f

# ทดสอบเช็กสถานะเน็ต (logged-in / notLogin / noInternet)
sudo /usr/local/bin/kmitl-autologin.sh check

# สั่ง login ทันทีแบบ manual
sudo /usr/local/bin/kmitl-autologin.sh login

# แก้ไข username / password ภายหลัง
sudo nano /etc/kmitl-autologin.env
sudo systemctl restart kmitl-autologin
```

## กรณีเจอปัญหา SSL Certificate
หากเครื่อง Server ฟ้อง certificate error ตอนเชื่อมต่อไปที่ `portal.kmitl.ac.th:19008` ให้แก้ใน `/etc/kmitl-autologin.env`:
```env
KMITL_INSECURE=1
```
แล้วสั่ง `sudo systemctl restart kmitl-autologin`

## ถอนการติดตั้ง
```bash
sudo systemctl disable --now kmitl-autologin
sudo rm -f /etc/systemd/system/kmitl-autologin.service /usr/local/bin/kmitl-autologin.sh /etc/kmitl-autologin.env
sudo systemctl daemon-reload
```
