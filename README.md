# Peniaphobia — FPGA Action-Survival RPG (Nexys A7-100T)

เกม Action-Survival RPG บนบอร์ด **Digilent Nexys A7-100T (`xc7a100tcsg324-1`)** พัฒนาด้วยภาษา Verilog HDL (16 โมดูล) พร้อม **Synchronous Block RAM** สำหรับสไปรต์/ฟอนต์ (`.mem` / `.coe`), ระบบแสดงผล VGA 640×480 @ 60 Hz, เสียง PWM 8 บิต, 7-Segment 8 หลัก, ไฟไซเรน `LED16` และระบบควบคุมผ่านจอย Nintendo ทาง USB-UART

---

## โครงสร้างโฟลเดอร์ (Repository Structure)

| โฟลเดอร์ / ไฟล์ | รายละเอียด |
| :--- | :--- |
| `src/` | โค้ด Verilog ทั้งหมด **16 โมดูล** (`top.v`, `game_logic.v`, `battle_logic.v`, `npc_ai.v`, `city_map.v`, `vga_controller.v`, `vga_renderer.v`, `overlay_renderer.v`, `battle_renderer.v`, `player_sprite.v`, `pixel_font.v`, `seven_seg_controller.v`, `audio_engine.v`, `debounce.v`, `uart_joy_rx.v`, `lfsr_prng.v`) |
| `constrs/` | ไฟล์กำหนดขาและ Timing Multicycle Constraints (`Nexys-A7-100T-Master.xdc`) |
| `sprites/` | ข้อมูลภาพสไปรต์และฟอนต์ 5×7 (`player_sprites.mem`, `player_sprites.coe`, `pixel_font.mem`, `pixel_font.coe`) สำหรับโหลดเข้า BRAM ผ่าน `$readmemh` / Vivado IP |
| `tools/` | สคริปต์ Python สำหรับเชื่อมต่อจอยเกม Nintendo / คีย์บอร์ด เข้ากับบอร์ด Nexys A7 ผ่าน USB-UART (`nintendo_joy_bridge.py`, `requirements.txt`) |

---

## วิธีลงและเปิดการควบคุมผ่านจอย (Nintendo USB-UART Controller Bridge)

ตัวเกมรองรับการเล่นด้วย **จอย Nintendo (USB หรือ Bluetooth)** หรือ **คีย์บอร์ดสำรอง** ส่งคำสั่งจากคอมพิวเตอร์เข้าขา `UART_TXD_IN` (`C4`, 115200 bps) ของบอร์ด Nexys A7 โดยทำงานร่วมกับปุ่มบนบอร์ดได้พร้อมกัน

### 1. สิ่งที่ต้องเตรียม (Prerequisites)
- **Python 3.10+** (ทดสอบแล้วบน Windows)
- จอย Nintendo แบบ USB หรือเชื่อมต่อ Bluetooth กับ PC แล้ว *(หากไม่มีจอย สามารถใช้คีย์บอร์ดผ่านโปรแกรมเดียวกันได้ทันที)*
- บอร์ด **Digilent Nexys A7-100T** ที่โปรแกรม Bitstream แล้ว และเสียบสาย Micro-USB **PROG / UART** เข้ากับ PC

### 2. ติดตั้งไลบรารีที่ต้องใช้
เปิด Terminal (PowerShell / Command Prompt) ในโฟลเดอร์โปรเจกต์ แล้วรัน:

```bash
pip install -r tools/requirements.txt
```

*(ติดตั้ง `pyserial>=3.5` และ `pygame>=2.5`)*

### 3. เปิดโปรแกรมเชื่อมจอยเข้าบอร์ด FPGA
เลือกคำสั่งใดคำสั่งหนึ่งต่อไปนี้ (เปิดหน้าต่างโปรแกรมทิ้งไว้ตลอดเวลาที่เล่น):

```bash
# 1) ค้นหาพอร์ต COM ของ Nexys A7 อัตโนมัติ (แนะนำ)
python tools/nintendo_joy_bridge.py

# 2) กรณีระบุพอร์ต COM เอง (เช็กเลข COM ได้ใน Device Manager -> Ports)
python tools/nintendo_joy_bridge.py --port COM4

# 3) ทดสอบปุ่มจอย / คีย์บอร์ดบนหน้าจอโดยยังไม่ต่อบอร์ด FPGA
python tools/nintendo_joy_bridge.py --dry-run
```

> **ตัวเลือกเสริม:** `--baud 115200` (ค่าเริ่มต้น), `--a-btn <index>`, `--b-btn <index>`

### 4. การตั้งค่าปุ่มจอย (Rebind) และปุ่มคีย์บอร์ดสำรอง
- **ตั้งค่าปุ่ม A / B ใหม่บนจอย:** คลิกที่หน้าต่างโปรแกรม Bridge แล้วกด:
  - **`F1`** -> กดปุ่มบนจอยที่ต้องการให้เป็นปุ่ม **A (ยืนยัน / โต้ตอบ / หยุด Timing Bar)**
  - **`F2`** -> กดปุ่มบนจอยที่ต้องการให้เป็นปุ่ม **B (ยกเลิก / ย้อนกลับ / เปิด ? Info / กดค้างเพื่อวิ่ง Sprint)**
  - กด **`ESC`** เพื่อยกเลิกการตั้งค่าปุ่ม — ค่าที่ตั้งจะถูกบันทึกอัตโนมัติลงใน `tools/joy_config.json`
- **คีย์บอร์ดสำรอง (Keyboard Fallback):**
  - **เดิน / เลื่อนเมนู:** `ลูกศร (Arrow Keys)` หรือ `W A S D`
  - **ปุ่ม A:** `Z` / `Spacebar` / `Enter`
  - **ปุ่ม B:** `X`

### 5. เช็กสถานะการเชื่อมต่อกับบอร์ด
- เมื่อหน้าต่างโปรแกรมขึ้น **`UART : Connected: COMx @ 115200`** และบอร์ดรับแพ็กเก็ต (`0x80..0xBF` ที่ 60 Hz) ได้สำเร็จ ไฟ **`LED[4]`** บนบอร์ด Nexys A7 จะสว่างค้าง
- เมื่อปิดโปรแกรม โปรแกรมจะส่งแพ็กเก็ตปล่อยปุ่มทั้งหมดให้โดยอัตโนมัติ

### 6. แก้ปัญหาเบื้องต้น (Troubleshooting)
- **ขึ้น `Could not auto-detect Nexys A7 COM port`:** ตรวจสอบว่าเสียบสาย Micro-USB ช่อง **PROG/UART** และเปิดสวิตช์บอร์ดแล้ว จากนั้นลองเช็กเลขพอร์ตใน Device Manager แล้วระบุ `--port COMx` เอง *(หมายเหตุ: ห้ามเปิด Serial Monitor ของโปรแกรมอื่นค้างไว้พร้อมกัน)*
- **ปุ่ม A กับ B สลับกัน:** กด **`F1`** แล้วกดปุ่มบนจอยเพื่อตั้ง A, กด **`F2`** เพื่อตั้ง B ได้ทันที
- **ขยับจอยไม่ติด:** ตรวจสอบหน้าต่าง `Peniaphobia - Nintendo UART Bridge` ว่าแสดงชื่อจอยในบรรทัด `Joy:` หรือไม่ หากเชื่อมต่อผ่าน Bluetooth ให้แพร์จอยกับ Windows ก่อนเปิดสคริปต์

---

## การควบคุมบนบอร์ด Nexys A7-100T

| อินพุต / เอาต์พุต | หน้าที่ในการเล่นเกม |
| :--- | :--- |
| **`BTNU / BTND / BTNL / BTNR`** | เดิน 4 ทิศทาง / เลื่อนเลือกเมนู (ใช้ร่วมกับ D-Pad จอยได้) |
| **`BTNC`** | ยืนยัน / ใช้งานจุดโต้ตอบ / หยุดเข็ม Timing Bar (ตรงกับปุ่ม A) |
| **`CPU_RESET`** | รีเซ็ตระบบทั้งหมด รวมถึงวงจรซิงค์จอ VGA |
| **`SW[0]`** | รีเซ็ตตัวเกมกลับหน้าเมนู โดยไม่ทำให้สัญญาณภาพ VGA ดับ |
| **`SW[1]`** | เปิด / ปิด หน้าต่างอัปเกรดสเตตัส (`ATK`, `HP`, `SPD`, `LUK`) |
| **`SW[2]`** | สลับการแสดงผล 7-Segment 4 หลักซ้าย (เวลา `MM.SS` / เลเวล & แต้มสเตตัส) |
| **`SW[3]`** | เปิด / ปิด มินิแมพเรดาร์มุมขวาบน |
| **`SW[4]`** | สวิตช์เปิดโหมด Hardcore (ค่าเริ่มต้น 1 ชีวิต) |
| **`SW[5]`** | วิ่งเร็วค้าง (`Sprint`) เทียบเท่ากดปุ่ม B ค้าง |
| **`SW[6]`** | ปิดเสียงทั้งหมด (`Audio Mute` via `AUD_SD`) |
| **`SW[15]`** | โหมดทดสอบ (`Cheat Mode`) |
| **`LED[15:0]` / `LED16_RGB`** | `LED[2]` ใกล้จุดเก็บของ, `LED[3]` ใกล้จุดโต้ตอบ, `LED[4]` จอยเชื่อมต่ออยู่, `LED[5]` มีแต้มสเตตัสเหลือ, `LED[6]` ปลดล็อกเมืองแล้ว, `LED[7]` สกปรก/ติดพิษ, **`LED16`** กะพริบไซเรนแดง-น้ำเงินตอนตำรวจไล่ |
| **`7-Segment (8 หลัก)`** | 4 หลักขวาแสดงเงิน (`$`), 4 หลักซ้ายแสดงเวลา / `E-HP` ศัตรูตอนต่อสู้ / เลเวลและแต้มสเตตัส |

---

## การ Build บน Vivado (Vivado 2024.2)

1. สร้างโปรเจกต์ RTL ใน **Vivado 2024.2** เลือกพาร์ต **`xc7a100tcsg324-1`** (Nexys A7-100T)
2. **Add Design Sources:**
   - เพิ่มไฟล์ Verilog ทั้งหมดใน `src/*.v`
   - เพิ่มไฟล์หน่วยความจำ **`sprites/player_sprites.mem`** และ **`sprites/pixel_font.mem`** *(Vivado จะจัดเป็น `Memory Initialization Files` สำหรับ `$readmemh` อัตโนมัติ)*
3. **Add Constraints:** เพิ่มไฟล์ `constrs/Nexys-A7-100T-Master.xdc`
4. ตั้ง Top Module เป็น `top` แล้วกด **Run Synthesis -> Run Implementation -> Generate Bitstream**

> **ข้อมูลทรัพยากรหลัง Synthesis (Vivado 2024.2):** `Slice LUTs: 19,129 (30.17%)`, `Flip-Flops: 2,075 (1.64%)`, `Block RAM: 21 Tiles (15.56% — 18 x RAMB36E1 + 6 x RAMB18E1)`, `DSPs: 8 (3.33%)` — `0 Errors`, `0 Critical Warnings`, `0 Latch`.

---

## คณะผู้จัดทำ (CPE222 — KMUTT)
1. นายกรดนัย ลิขิตพัฒนะกุล (68070501001)
2. นายกลวัชร สถิตโพธิ์ศรี (68070501003)
3. นายวิชญ์ กุลลาวัณย์ (68070501048)
4. นายภูริภัทร์ รักประกอบกิจ (68070501079)
5. นายภูริ แย้มกลีบ (68070501080)
