# KMITL Auto-Login Best Practices (CLAB Network)

คู่มือแนวทางปฏิบัติที่ดี (Best Practices) สำหรับการติดตั้ง ดูแลรักษา และจัดการความปลอดภัยของระบบ Auto-Login เครือข่าย KMITL บน MikroTik Router (RouterOS v6 / v7) และเครื่อง Linux Server

---

## 1. สถาปัตยกรรมที่แนะนำ (Where to Authenticate)

### ✅ ทำ Authen ที่ตัว Router (Gateway) เพียงจุดเดียว
- ในเครือข่ายที่มี NAT (เช่น วง CLAB `192.168.88.0/24` หลัง MikroTik `192.168.88.1`) ระบบ KMITL Portal จะยืนยันตัวตนจาก **WAN IP** และ **MAC Address ของพอร์ต `ether1`** บน Router
- การรัน Auto-Login บนตัว MikroTik โดยตรงจะทำให้ **ทุกเครื่องในวง LAN** (Proxmox `morlet`, VM ต่างๆ, Grafana และเครื่องแอดมิน) ออกอินเทอร์เน็ตได้พร้อมกันโดยไม่ต้องรันสคริปต์ซ้ำบนแต่ละเครื่อง

### ⚠️ ห้ามรัน Auto-Login ซ้อนกันหลายอุปกรณ์
- หากติดตั้งสคริปต์บน MikroTik แล้ว **ต้องปิดสคริปต์หรือ VM ที่เคยใช้ authen (เช่น VM `192.168.88.12`)** เพื่อป้องกันไม่ให้สองอุปกรณ์ยิง login แข่งกันหรือทำให้ session หลุด

### กรณีเครื่อง Linux Server ต่อตรงเข้าเครือข่าย KMITL (ไม่ผ่าน NAT)
- ค่อยใช้สคริปต์ Bash + `systemd` บนตัว Server โดยตรง (Auto-detect interface, IPv4, MAC) และเก็บรหัสผ่านแยกไว้ใน `/etc/kmitl-autologin.env` พร้อมตั้งสิทธิ์ `chmod 600` (อ่านได้เฉพาะ `root`)

---

## 2. แนวทางการตั้งค่าสคริปต์บน MikroTik (RouterOS v6 & v7)

สคริปต์ [`Auto-Login-KMITL-v6.rsc`](https://github.com/Doonminus2/Auto-Login-KMITL-Mikrotik-routerOS-6) สามารถทำงานได้ **ทั้งบน RouterOS v6.43+ และ RouterOS v7** โดยมีแนวทางตั้งค่าที่แนะนำดังนี้:

1. **เว้นช่อง `IP` ว่างไว้ตอนติดตั้ง**
   - เพื่อให้สคริปต์ดึง WAN IP จาก DHCP Client บน `ether1` อัตโนมัติ หาก DHCP เปลี่ยน IP ในอนาคต สคริปต์จะยังคงล็อกอินได้โดยไม่ต้องแก้ config
2. **กรอก Username โดยไม่ต้องใส่ `@kmitl.ac.th`**
   - ใช้เฉพาะชื่อบัญชี เช่น `techno_com`
3. **คงพฤติกรรม Heartbeat แบบปลอดภัย**
   - ตรวจการเชื่อมต่อด้วย `generate_204` ทุก 1 นาที
   - ยิง re-login **เฉพาะเมื่อตรวจเน็ตไม่ผ่านจริงๆ** (หาก endpoint heartbeat `nani.csc.kmitl.ac.th` ล่ม แต่เน็ตยังออกได้ จะไม่ยิง login ซ้ำทุกนาที)
4. **ตรวจสิทธิ์และ Scheduler ทั้ง 3 ตัวหลังติดตั้ง**
   - `AutoLogin-AutoStart` — ทำงานอัตโนมัติตอนบูตเครื่อง
   - `AutoLogin-Heartbeat` — ตรวจเน็ตทุก 1 นาที
   - `AutoLogin-AutoReLogin` — ตรวจ session ซ้ำทุก 9 ชั่วโมง

---

## 3. แนวทางการ Remote และ Deploy อย่างปลอดภัย

- **ไม่เปิด Port Forward (SSH / Winbox) จากฝั่ง WAN** — ใช้ **Tailscale** เพื่อเข้าถึงเครือข่ายภายในแทน
- **กรณีบัญชี Tailscale แชร์ข้าม Tailnet** (Subnet route `192.168.88.0/24` ไม่ถูกส่งข้ามบัญชี):
  - ใช้เครื่อง `morlet` (Tailscale IP) เป็น **Jump Host** สำหรับ SSH / SCP / Winbox Tunnel

### คำสั่งติดตั้งผ่าน PowerShell (Jump ผ่าน `morlet`)
```powershell
# 1. ส่งไฟล์ขึ้น MikroTik (ใส่ -O เพื่อให้ใช้ได้ทั้ง RouterOS v6 และ v7)
scp -O -J root@<TAILSCALE_IP_MORLET> Auto-Login-KMITL-v6.rsc admin@192.168.88.1:/

# 2. SSH เข้า MikroTik
ssh -J root@<TAILSCALE_IP_MORLET> admin@192.168.88.1
```

### คำสั่งเปิด Winbox ผ่าน SSH Tunnel (กรณีอยากใช้ GUI)
```powershell
ssh -L 8291:192.168.88.1:8291 root@<TAILSCALE_IP_MORLET>
```
จากนั้นเปิด **Winbox** แล้วเชื่อมต่อไปที่ `127.0.0.1`

> **ข้อจำกัดสำคัญ:** หากอินเทอร์เน็ตในห้องแล็บหลุด (ยังไม่ได้ authen) ตัว Tailscale บน `morlet` จะออกเน็ตไม่ได้ ต้องเชื่อมต่อเข้าวง LAN ของ MikroTik โดยตรง (สาย LAN หรือ Wi-Fi ห้องแล็บ) เพื่อเข้า `192.168.88.1`

---

## 4. การตรวจสอบและดูแลรักษา (Verification & Troubleshooting)

### ตรวจสอบหลังติดตั้ง
```routeros
# ทดสอบยิง Login ด้วยมือ (ควรคืนค่า true)
/system script run AutoLogin-Login

# ดู Log เฉพาะของสคริปต์ Auto-Login (ควรขึ้น [Auto-Login] Login Successful.)
/log print where message~"\\[Auto-Login\\]" topics~"script"

# ตรวจสอบสถานะและจำนวนรอบการทำงานของ Scheduler
/system scheduler print where name~"AutoLogin"

# ตรวจสอบเวอร์ชัน RouterOS
/system resource print
```

### แก้ไข Username / Password ภายหลัง
- เข้า **System → Scripts → `AutoLogin-Config`** (หรือผ่าน Terminal: `/system script edit AutoLogin-Config source`)
- แก้ค่า `username`, `password`, หรือ `ipaddress` แล้วทดสอบรัน `/system script run AutoLogin-Login`

### ปัญหาที่พบบ่อย
| อาการ / Log | สาเหตุที่เป็นไปได้ | วิธีแก้ |
| :--- | :--- | :--- |
| `Network Error` | ติดต่อ `portal.kmitl.ac.th:19008` ไม่ได้ | เช็กว่า `ether1` ได้รับ DHCP IP (`/ip dhcp-client print`) และ DNS ทำงานปกติ |
| `Can not login... server-msg: ...` | บัญชีหรือรหัสผ่านไม่ถูกต้อง / บัญชีหมดอายุ | ตรวจสอบค่าใน `AutoLogin-Config` |
| `Can not login...` ไม่มี `server-msg` | Portal ตอบกลับเป็นหน้า HTML ไม่ใช่ JSON | เช็กว่า `ether1` ต่ออยู่กับวง KMITL จริง และเช็ก URL portal ล่าสุด |
| `Login Successful.` วนทุก 1 นาทีแต่ `ping 1.1.1.1` ไม่ผ่าน | ค่า `acip` ไม่ตรงกับ Access Controller ของตึก/วงนั้น (เช่น `10.252.13.10` vs `10.252.41.10`) | ใช้สคริปต์เวอร์ชันที่ดึง `ac-ip` อัตโนมัติจากหน้า Captive Portal (หัวข้อ 7) |
| `Script Error: true` ตอน `/import` บน RouterOS v7 | พฤติกรรมปกติของ RouterOS v7 เมื่อ `/import` เรียกสคริปต์ที่จบด้วย `:return true;` (ไม่ใช่ error จริง) | ยืนยันผลจริงด้วย `/log print` และ `/ping 1.1.1.1 count=3` |
| อัปเดตสคริปต์แล้ว `/import` แต่ยังทำงานเหมือนเดิม | `scp` ไม่ได้ทับไฟล์ `.rsc` เดิมบน MikroTik | ลบไฟล์เก่าก่อน (`/file remove Auto-Login-KMITL-v6.rsc`) แล้ว `scp` โดยระบุชื่อไฟล์ปลายทางเต็ม (`admin@192.168.88.1:/Auto-Login-KMITL-v6.rsc`) |
| `run-count` ของ `AutoLogin-Heartbeat` ไม่เพิ่ม | Scheduler ถูก disable หรือ policy ไม่ครบ | ตรวจสอบด้วย `/system scheduler print detail where name~"AutoLogin"` |

### บทเรียนจากปัญหาที่พบจริง (Incident Knowledge Base)

1. **`ac-ip` ต่างกันในแต่ละตึก/วงเครือข่าย (ต้นเหตุ `Login Successful.` วนทุกนาทีแต่เน็ตออกไม่ได้)**
   - **อาการ:** `morlet` ขึ้น Offline บน Tailscale, `ping 1.1.1.1` timeout แต่ log บน MikroTik ขึ้น `Lost Connection (Heartbeat check). Retrying login...` → `Login Successful.` วนซ้ำทุก 1 นาที
   - **สาเหตุ:** สคริปต์ต้นฉบับ hardcode `acip="10.252.13.10"` แต่เครือข่ายห้อง CLAB ใช้ Access Controller เป็น **`10.252.41.10`** ทำให้ Portal ตอบ `"success":true` ไปเปิดสิทธิ์ผิดเครื่อง AC
   - **วิธีเช็กค่า `ac-ip` จริงของวง:**
     ```routeros
     :put ([/tool fetch url="http://neverssl.com" as-value output=user]->"data")
     ```
     มองหาพารามิเตอร์ `ac-ip=...` ในแท็ก `<META http-equiv="refresh" ...>`
   - **การป้องกันถาวร:** สคริปต์ในหัวข้อ 7 ถูกปรับให้ดึง `ac-ip=` จากหน้า Captive Portal อัตโนมัติ (fallback `10.252.41.10`) และพิมพ์ `(acip=...)` ใน log ทุกครั้ง

2. **`CheckConnection` บน RouterOS v7 และกรณี DNS `1.1.1.1` ถูกบล็อก**
   - **สาเหตุ:** สคริปต์เดิมยิง `http://$googleIP/generate_204` ด้วย IP ตรงๆ (ไม่มี Host header) ซึ่งมักตรวจพลาดบน RouterOS v7 และหาก KMITL บล็อก DNS `1.1.1.1` ตอน session หลุด สคริปต์เดิมจะคืนค่า `noInternet` ทำให้ Heartbeat ไม่ยอมสั่ง login ใหม่
   - **การป้องกันถาวร:** เปลี่ยนมาใช้ `http://connectivitycheck.gstatic.com/generate_204` พร้อม fallback `/ping 1.1.1.1 count=2` หากทั้งคู่ไม่ผ่านจะคืน `notLogin` เพื่อสั่ง re-login ทันที

3. **ขั้นตอนวินิจฉัยเร็วเมื่อ `morlet` ขึ้น Offline บน Tailscale**
   - เมื่อเน็ตในห้องแล็บหลุด จะ remote ผ่าน Tailscale ไม่ได้ ต้องเข้าวง LAN ห้องแล็บโดยตรง (สาย LAN หรือ Wi-Fi ห้องแล็บ) แล้วรันเช็กตามลำดับ:
     ```routeros
     /ip dhcp-client print
     /ip route print where dst-address=0.0.0.0/0
     :put ([/tool fetch url="http://neverssl.com" as-value output=user]->"data")
     /ping 1.1.1.1 count=3
     ```
   - หากแก้สคริปต์แล้วอัปโหลดใหม่ผ่าน `scp` ให้ลบไฟล์เดิมบน MikroTik ก่อนเสมอ (`/file remove Auto-Login-KMITL-v6.rsc`) แล้วค่อย `scp` ระบุชื่อไฟล์ปลายทางให้ครบ (`admin@192.168.88.1:/Auto-Login-KMITL-v6.rsc`) เพื่อป้องกันการ `/import` ไฟล์เก่าซ้ำ

---

## 5. แนวทางความปลอดภัย (Security Best Practices)

1. **ระวังรหัสผ่านหลุดใน `/export`**
   - สคริปต์เก็บ Username/Password ไว้เป็นข้อความธรรมดาใน `AutoLogin-Config` ซึ่งจะติดออกไปในคำสั่ง `/export` ด้วย
   - **ห้ามแชร์หรืออัปโหลดไฟล์ `.rsc` ที่ export ออกมาลง Git/ที่สาธารณะ** ก่อนลบบรรทัด `AutoLogin-Config` ออก
2. **ลบไฟล์ติดตั้งชั่วคราวหลังใช้งานเสร็จ**
   ```routeros
   /file remove Auto-Login-KMITL-v6.rsc
   ```
3. **จำกัดการเข้าถึง Management Services**
   - เปิดเฉพาะ `ssh` และ `winbox` โดยจำกัด `address=192.168.88.0/24`
   - ปิดบริการที่ไม่ใช้ (`telnet`, `ftp`, `www`, `www-ssl`, `api`, `api-ssl`)
   - ใช้ SSH Key แทนรหัสผ่านสำหรับบัญชี `admin` เมื่อเป็นไปได้
4. **จัดการเอกสารและรหัสผ่านอย่างปลอดภัย**
   - หลีกเลี่ยงการเก็บรหัสผ่าน (Router, Proxmox, KMITL) เป็นข้อความธรรมดาในเอกสารที่แชร์แบบสาธารณะ (Anyone with the link)
   - ใช้ Password Manager หรือจำกัดสิทธิ์ไฟล์เฉพาะผู้ดูแลระบบเท่านั้น
5. **สำรองการตั้งค่า (Backup) สม่ำเสมอ**
   - สำรองแบบเข้ารหัสทุกครั้งหลังปรับเปลี่ยนค่า:
     ```routeros
     /system backup save name=CLAB-YYYYMMDD password=<ตั้งรหัสผ่าน>
     ```
   - ดาวน์โหลดไฟล์ `.backup` ออกมาเก็บไว้นอกตัว Router เผื่อกรณีอุปกรณ์เสียหาย

---

## 6. Quick Reference Cheat Sheet

```routeros
# Import สคริปต์
/import file-name=Auto-Login-KMITL-v6.rsc

# ทดสอบล็อกอินทันที
/system script run AutoLogin-Login

# ดู Log การล็อกอิน
/log print where message~"\\[Auto-Login\\]" topics~"script"

# เช็ก Scheduler
/system scheduler print where name~"AutoLogin"

# เช็ก WAN IP บน ether1 และ Default Route
/ip dhcp-client print
/ip route print where dst-address=0.0.0.0/0

# เช็กหน้า Captive Portal และค่า ac-ip จริงของวง
:put ([/tool fetch url="http://neverssl.com" as-value output=user]->"data")

# ทดสอบออกเน็ตจริง
/ping 1.1.1.1 count=3

# ลบไฟล์ติดตั้งชั่วคราว (ทำก่อน scp ทับไฟล์ใหม่เสมอ)
/file remove Auto-Login-KMITL-v6.rsc
```

---

## 7. ตัวสคริปต์ Auto-Login ฉบับเต็ม (`Auto-Login-KMITL-v6.rsc`)

คัดลอกโค้ดด้านล่างไปบันทึกเป็นไฟล์ `Auto-Login-KMITL-v6.rsc` เพื่อนำไปอัปโหลดและ `/import` บน MikroTik ได้ทันที (ใช้ได้ทั้ง RouterOS v6.43+ และ v7):

```routeros
# Auto-Login-KMITL for RouterOS v6 (target: 6.45.9, RB951Ui-2nD)
# Port of CE-HOUSE/Auto-Login-KMITL-Mikrotik, which needs v7.13 for JSON parsing.
# Changes vs upstream:
#   1. ParseJSON rewritten with :find/:pick (no v7 JSON command)
#   2. Login counts as successful only when "success":true is in the reply
#   3. Empty IP in config = read the WAN IP from the DHCP client on ether1
#   4. Heartbeat re-logs in only when the connection check fails, not when the
#      nani heartbeat endpoint is unreachable
# Endpoints, payload and schedulers are unchanged from upstream.

################################# Login script ################################

:if ([/system script find name="Auto-Login-KMITL"] != "") do={
  /system script set "Auto-Login-KMITL" name="AutoLogin-Login"; # rename old
}
:if ([/system script find name="AutoLogin-Login"] = "") do={
  /system script add name="AutoLogin-Login";
}
/system script set "AutoLogin-Login" policy=policy,read,test,write source={
  :log debug "[Auto-Login] Logging in...";
  
  # Ensure utilities are loaded
  global ParseJSON;
  local isRunUtility false;
  if (!any $ParseJSON) do={
    /system script run "AutoLogin-Utility";
    :set isRunUtility true;
  }

  # Load Config
  :local config [:parse (":return {" . [/system script get AutoLogin-Config source] . "};")]
  :local account [$config];
  
  # Resolve Server IP
  :local serverIP;
  :do {
    :set serverIP [:resolve portal.kmitl.ac.th];
  } on-error={
    # Fallback DNS
    :set serverIP [:resolve server=1.1.1.1 portal.kmitl.ac.th];
  }

  # Prepare Payload
  :local macRaw [/interface ethernet get [/interface ethernet find default-name=ether1] mac-address];
  :local umac ([:pick $macRaw 0 2] . [:pick $macRaw 3 5] . [:pick $macRaw 6 8] . [:pick $macRaw 9 11] . [:pick $macRaw 12 14] . [:pick $macRaw 15 17]);
  # Auto-detect ac-ip from captive portal redirect (fallback: 10.252.41.10)
  :local acip "10.252.41.10";
  :do {
    :local probe ([/tool fetch url="http://connectivitycheck.gstatic.com/generate_204" as-value output=user]->"data");
    :local pos [:find $probe "ac-ip="];
    :if ([:typeof $pos] != "nil") do={
      :set pos ($pos + 6);
      :local end [:find $probe "&" $pos];
      :if ([:typeof $end] = "nil") do={ :set end [:find $probe "\"" $pos]; }
      :if ([:typeof $end] != "nil") do={
        :set acip [:pick $probe $pos $end];
      }
    }
  } on-error={}
  # v6: empty ipaddress in config = use the address the DHCP client got on ether1
  :local uaddress ($account->"ipaddress");
  :if ([:len $uaddress] = 0) do={
    :local wan [/ip dhcp-client get [/ip dhcp-client find interface=ether1] address];
    :set uaddress [:pick $wan 0 [:find $wan "/"]];
  }
  :local data "userName=$($account->"username")&userPass=$($account->"password")&uaddress=$uaddress&umac=$umac&agreed=1&acip=$acip&authType=1";
  :local url "https://portal.kmitl.ac.th:19008/portalauth/login";

  # Execute Login
  :local content;
  :do {
    :set content ([/tool fetch http-method=post http-data=$data url=$url as-value output=user]->"data");
  } on-error={
    :log error "[Auto-Login] Network Error - Could not connect to authentication server. Check logs for details.";
    :return false;
  }

  # Verify Success
  :if ([$ParseJSON $content "success"] != true) do={
    :log error "[Auto-Login] Can not login... server-msg: $[$ParseJSON $content "message"]";
    :return false;
  }

  :log info "[Auto-Login] Login Successful (acip=$acip).";

  # Set scheduler for heartbeat and AutoReLogin
  /system scheduler set "AutoLogin-AutoReLogin" start-date=[/system clock get date] start-time=[/system clock get time];

  if ($isRunUtility) do={
    global UnloadUtil; $UnloadUtil;
  }

  :return true;
};

################################ Utility script ###############################

:if ([/system script find name="AutoLogin-Utility"] = "") do={
  /system script add name="AutoLogin-Utility";
}
/system script set "AutoLogin-Utility" policy=policy,read,test,write source={
  :global CheckConnection do={
    # Detect captive portal via gstatic generate_204 (uses proper Host header, works on v6 & v7)
    :local res;
    :do {
      :set res [/tool fetch url="http://connectivitycheck.gstatic.com/generate_204" as-value output=user];
      :if (($res->"status") = "finished" && [:len ($res->"data")] = 0) do={
        :return "logged-in";
      } else={
        :return "notLogin";
      }
    } on-error={
      # Fallback: if fetch fails, test ping to distinguish online vs blocked
      :if ([/ping 1.1.1.1 count=2] > 0) do={
        :return "logged-in";
      }
      :return "notLogin";
    }
  }

  # v6: minimal JSON reader. $1 = JSON text, $2 = top-level key.
  # Returns true/false, the string value, the raw number/null text, or "" if the key is missing.
  :global ParseJSON do={
    :local key ("\"" . $2 . "\"");
    :local pos [:find $1 $key];
    :if ([:typeof $pos] = "nil") do={ :return ""; }
    :set pos ($pos + [:len $key]);
    :while ([:pick $1 $pos] = " " || [:pick $1 $pos] = ":") do={ :set pos ($pos + 1); }
    :if ([:pick $1 $pos] = "\"") do={
      :local end [:find $1 "\"" $pos];
      :return [:pick $1 ($pos + 1) $end];
    }
    :if ([:pick $1 $pos ($pos + 4)] = "true") do={ :return true; }
    :if ([:pick $1 $pos ($pos + 5)] = "false") do={ :return false; }
    :local end [:find $1 "," $pos];
    :if ([:typeof $end] = "nil") do={ :set end [:find $1 "}" $pos]; }
    :return [:pick $1 $pos $end];
  }

  :global UnloadUtil do={
    global CheckConnection; set CheckConnection;
    global ParseJSON; set ParseJSON;
    global UnloadUtil; set UnloadUtil;
  }
}

############################# AutoStart scheduler #############################

:if ([/system scheduler find name="AutoLogin-AutoStart"] = "") do={
  /system scheduler add name="AutoLogin-AutoStart";
}
/system scheduler set "AutoLogin-AutoStart" start-time=startup policy=policy,read,test,write on-event={
  :delay 10s;
  :log debug "[Auto-Login] Startup check...";
  /system script run "AutoLogin-Utility";
  global CheckConnection;
  
  :while ([$CheckConnection] = "noInternet") do={
    :delay 3s;
    :log debug "[Auto-Login] Waiting for network link...";
  }

  /system script run "AutoLogin-Login";
  global UnloadUtil; $UnloadUtil;
};

############################ AutoReLogin scheduler ############################

:if ([/system scheduler find name="AutoLogin-AutoReLogin"] = "") do={
  /system scheduler add name="AutoLogin-AutoReLogin";
}
/system scheduler set "AutoLogin-AutoReLogin" interval=[:totime "09h00m00s"] policy=policy,read,test,write on-event={
  :log debug "[Auto-Login] Checking session status...";
  /system script run "AutoLogin-Utility";
  global CheckConnection;
  :local loop 0;
  
  :do {
    :local internet [$CheckConnection];
    :if ($internet = "noInternet") do={
      global UnloadUtil; $UnloadUtil;
      :return false;
    }
    :if ($internet = "notLogin") do={
      :set loop 200; # Break loop
    } else={
      :log debug "[Auto-Login] Internet accessible. Re-checking in 1s...";
      :set loop ($loop + 1);
      :delay 1s;
    }
  } while=($loop < 10);

  :if ($loop != 200) do={
    :log warning "[Auto-Login] Session timeout reached but internet still works. Skipping login.";
    global UnloadUtil; $UnloadUtil;
    :return false;
  }

  /system script run "AutoLogin-Login";
  global UnloadUtil; $UnloadUtil;
};

############################# Heartbeat scheduler #############################
:if ([/system scheduler find name="AutoLogin-Hearbeat"] != "") do={
  /system scheduler set "AutoLogin-Hearbeat" name="AutoLogin-Heartbeat";
}
:if ([/system scheduler find name="AutoLogin-Heartbeat"] = "") do={
  /system scheduler add name="AutoLogin-Heartbeat";
}
/system scheduler set "AutoLogin-Heartbeat" interval=[:totime "0h01m00s"] policy=policy,read,test,write on-event={
  /system script run "AutoLogin-Utility";
  global CheckConnection; 
  global ParseJSON;
  
  :if ([$CheckConnection] = "notLogin") do={
    :log warning "[Auto-Login] Lost Connection (Heartbeat check). Retrying login...";
    /system script run "AutoLogin-Login";
  } else={
    # Prepare Config
    :local config [:parse (":return {" . [/system script get AutoLogin-Config source] . "};")]
    :local account [$config];
    
    :local url "https://nani.csc.kmitl.ac.th/network-api/data/";
    :local data "username=$($account->"username")&os=Chrome v116.0.5845.141 on Windows 10 64-bit&speed=1.29&newauth=1";
    :local content;

    # v6 port: the connection check above already passed, so a failed nani heartbeat
    # is only logged at debug level and does not trigger a re-login.
    # (nani.csc.kmitl.ac.th was unreachable on 2026-11-11, which made upstream re-login every minute.)
    :do {
      :set content ([/tool fetch http-method=post http-data=$data url=$url as-value output=user]->"status");
    } on-error={
      :set content "unreachable";
    }
    
    :if ($content = "finished") do={
      :log debug "[Auto-Login] HeartBeat OK.";
    } else={
      :log debug "[Auto-Login] HeartBeat endpoint $content, internet still OK. No re-login.";
    }
  }

  global UnloadUtil; $UnloadUtil;
};

############################### Setup New Script ##############################
:if ([/system script find name="AutoLogin-Config"] = "") do={
  global loginUser; global loginPass; global loginIP;
  :if (!any $loginUser || !any $loginPass) do={
    :local input do={
      :local out "";
      :local mask "";
      :local in "";
      :local ascii " !\"#\$%&'()*+,-./0123456789:;<=>\?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~";
      :if (!any $1) do={
        :set $1 "enter text";
      }
      :put "$1 : ";
      :do {
        /terminal cuu count=1;
        /terminal el;
        :if ($2 = true) do={
          :put "$1 : $mask";
        } else={
          :put "$1 : $out";
        }
        :set in [/terminal inkey timeout=60];
        :if (32 <= $in && $in < 128) do={
          :local char [:pick $ascii ($in-32)]
          :set out ($out . $char);
          :set mask ($mask . "*");
        } else={
          if ($in = 8) do={
            :set out [:pick $out 0 ([:len $out] - 1)]
            :set mask [:pick $mask 0 ([:len $mask] - 1)]
          }
        }
      } while=(in != 13); # enter
      :return $out
    };

    :put "Please enter your username and password to use auto-login";
    :put "Do not enter @kmitl.ac.th in username"
    :put "IP: press Enter with nothing typed to use the WAN IP from DHCP on ether1"
    :set loginUser [$input "Username"];
    :set loginPass [$input "Password" true];
    :set loginIP [$input "IP"];
  }
  /system script add name="AutoLogin-Config" dont-require-permissions=yes source="username=\"$loginUser\";\r\npassword=\"$loginPass\";\r\nipaddress=\"$loginIP\";";
  set loginUser; set loginPass; set loginIP;
}

/system script run "AutoLogin-Utility";
:global CheckConnection;
:local internet [$CheckConnection];
:if ($internet = "notLogin") do={
  :put "Let's login. (Watch status in log)";
  /system script run "AutoLogin-Login";
} else={
  :if ($internet = "logged-in") do={
    :put "Now internet is accessible, Do you want to re-login (y/N)";
    :local in [/terminal inkey timeout=60];
    :if (($in %32) = 25) do={
      :put "Let's login. (Watch status in log)";
      /system script run "AutoLogin-Login";
    }
  }
}
global UnloadUtil; $UnloadUtil;

:put "Finish setup";
```
