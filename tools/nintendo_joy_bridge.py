"""PC-to-FPGA USB-UART bridge for Nintendo-format USB/Bluetooth controllers.

Reads D-Pad + A/B buttons from a Nintendo-style gamepad (via pygame) with
keyboard fallback, and streams 1-byte packets at 60 Hz over USB-UART (115200 8N1)
to the Nexys A7-100T FPGA board.

Packet format (1 byte, 0x80..0xBF):
    bit 7..6 : 2'b10 (header)
    bit 5    : B
    bit 4    : A
    bit 3    : Right
    bit 2    : Left
    bit 1    : Down
    bit 0    : Up
"""

import argparse
import json
import os
import sys
from typing import Optional

import pygame
import serial
import serial.tools.list_ports

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
CONFIG_PATH = os.path.join(SCRIPT_DIR, "joy_config.json")


def load_config() -> dict:
    """Load saved button mappings from tools/joy_config.json."""
    default_cfg = {"a_btn": 1, "b_btn": 0}
    if os.path.exists(CONFIG_PATH):
        try:
            with open(CONFIG_PATH, "r", encoding="utf-8") as fh:
                data = json.load(fh)
            default_cfg["a_btn"] = int(data.get("a_btn", 1))
            default_cfg["b_btn"] = int(data.get("b_btn", 0))
        except (OSError, ValueError, TypeError):
            pass
    return default_cfg


def save_config(a_btn: int, b_btn: int) -> None:
    """Persist button mappings to tools/joy_config.json."""
    try:
        with open(CONFIG_PATH, "w", encoding="utf-8") as fh:
            json.dump({"a_btn": a_btn, "b_btn": b_btn}, fh, indent=2)
    except OSError as exc:
        print(f"[WARN] Could not save {CONFIG_PATH}: {exc}")


def find_nexys_port() -> Optional[str]:
    """Auto-detect Digilent / FTDI USB-UART COM port for Nexys A7-100T."""
    ports = list(serial.tools.list_ports.comports())
    # Prefer Digilent / FTDI USB Serial ports (VID 0x0403)
    for port in ports:
        desc = f"{port.description} {port.manufacturer or ''} {port.hwid or ''}".lower()
        if "digilent" in desc or "ftdi" in desc or "vid:pid=0403" in desc:
            return port.device
    for port in ports:
        if "usb serial" in (port.description or "").lower():
            return port.device
    return ports[0].device if len(ports) == 1 else None


def read_controller_state(
    joy: Optional[pygame.joystick.Joystick],
    keys: pygame.key.ScancodeWrapper,
    a_btn: int,
    b_btn: int,
) -> tuple[int, int, int, int, int, int, list[int]]:
    """Read D-Pad + A/B from joystick and keyboard fallback."""
    up = int(keys[pygame.K_UP] or keys[pygame.K_w])
    down = int(keys[pygame.K_DOWN] or keys[pygame.K_s])
    left = int(keys[pygame.K_LEFT] or keys[pygame.K_a])
    right = int(keys[pygame.K_RIGHT] or keys[pygame.K_d])
    btn_a = int(keys[pygame.K_z] or keys[pygame.K_SPACE] or keys[pygame.K_RETURN])
    btn_b = int(keys[pygame.K_x])
    raw_pressed: list[int] = []

    if joy is not None:
        num_btns = joy.get_numbuttons()
        for idx in range(num_btns):
            if joy.get_button(idx):
                raw_pressed.append(idx)

        if 0 <= a_btn < num_btns and joy.get_button(a_btn):
            btn_a = 1
        if 0 <= b_btn < num_btns and joy.get_button(b_btn):
            btn_b = 1

        if joy.get_numhats() > 0:
            hat_x, hat_y = joy.get_hat(0)
            if hat_y > 0:
                up = 1
            elif hat_y < 0:
                down = 1
            if hat_x < 0:
                left = 1
            elif hat_x > 0:
                right = 1

        if joy.get_numaxes() >= 2:
            ax_x = joy.get_axis(0)
            ax_y = joy.get_axis(1)
            if ax_y < -0.5:
                up = 1
            elif ax_y > 0.5:
                down = 1
            if ax_x < -0.5:
                left = 1
            elif ax_x > 0.5:
                right = 1

    return up, down, left, right, btn_a, btn_b, raw_pressed


def build_packet(up: int, down: int, left: int, right: int, btn_a: int, btn_b: int) -> bytes:
    """Encode controller state into the 1-byte UART packet."""
    val = 0x80 | (btn_b << 5) | (btn_a << 4) | (right << 3) | (left << 2) | (down << 1) | up
    return bytes([val])


def main() -> int:
    parser = argparse.ArgumentParser(description="Nintendo USB/BT Controller -> Nexys A7 UART Bridge")
    parser.add_argument("--port", help="Serial COM port (e.g. COM4). Auto-detects if omitted.")
    parser.add_argument("--baud", type=int, default=115200, help="UART baud rate (default: 115200)")
    parser.add_argument("--a-btn", type=int, default=None, help="Joystick button index for A")
    parser.add_argument("--b-btn", type=int, default=None, help="Joystick button index for B")
    parser.add_argument("--dry-run", action="store_true", help="Run GUI without opening serial port")
    args = parser.parse_args()

    cfg = load_config()
    a_btn = args.a_btn if args.a_btn is not None else cfg["a_btn"]
    b_btn = args.b_btn if args.b_btn is not None else cfg["b_btn"]

    ser: Optional[serial.Serial] = None
    port_name = args.port or (None if args.dry_run else find_nexys_port())
    serial_status = "DRY-RUN (No Serial)"

    if not args.dry_run:
        if port_name is None:
            ports = [p.device for p in serial.tools.list_ports.comports()]
            print("[ERROR] Could not auto-detect Nexys A7 COM port.")
            print(f"        Available ports: {ports or 'None'}")
            print("        Pass --port COMx or --dry-run to test controller input.")
            return 1
        try:
            ser = serial.Serial(port_name, args.baud, timeout=0)
            serial_status = f"Connected: {port_name} @ {args.baud}"
        except serial.SerialException as exc:
            print(f"[ERROR] Failed to open {port_name}: {exc}")
            return 1

    pygame.init()
    pygame.joystick.init()
    screen = pygame.display.set_mode((440, 250))
    pygame.display.set_caption("Peniaphobia - Nintendo UART Bridge")
    font = pygame.font.SysFont("consolas", 16)
    font_small = pygame.font.SysFont("consolas", 13)
    clock = pygame.time.Clock()

    joy: Optional[pygame.joystick.Joystick] = None
    if pygame.joystick.get_count() > 0:
        joy = pygame.joystick.Joystick(0)
        joy.init()

    rebind_target: Optional[str] = None
    running = True

    try:
        while running:
            for event in pygame.event.get():
                if event.type == pygame.QUIT:
                    running = False
                elif event.type == pygame.JOYDEVICEADDED:
                    if joy is None:
                        joy = pygame.joystick.Joystick(event.device_index)
                        joy.init()
                elif event.type == pygame.JOYDEVICEREMOVED:
                    if joy is not None and joy.get_instance_id() == event.instance_id:
                        joy = None
                        if pygame.joystick.get_count() > 0:
                            joy = pygame.joystick.Joystick(0)
                            joy.init()
                elif event.type == pygame.KEYDOWN:
                    if event.key == pygame.K_F1:
                        rebind_target = "A"
                    elif event.key == pygame.K_F2:
                        rebind_target = "B"
                    elif event.key == pygame.K_ESCAPE:
                        rebind_target = None
                elif event.type == pygame.JOYBUTTONDOWN and rebind_target is not None:
                    if rebind_target == "A":
                        a_btn = event.button
                    else:
                        b_btn = event.button
                    save_config(a_btn, b_btn)
                    rebind_target = None

            keys = pygame.key.get_pressed()
            up, down, left, right, btn_a, btn_b, raw_pressed = read_controller_state(
                joy, keys, a_btn, b_btn
            )
            pkt = build_packet(up, down, left, right, btn_a, btn_b)

            if ser is not None:
                try:
                    ser.write(pkt)
                except serial.SerialException as exc:
                    serial_status = f"Serial Lost: {exc}"
                    ser.close()
                    ser = None

            # Render compact status UI
            screen.fill((22, 24, 34))
            joy_name = joy.get_name()[:36] if joy is not None else "None (Keyboard fallback active)"
            lines = [
                (f"UART : {serial_status}", (120, 235, 140) if ser else (250, 180, 90)),
                (f"Joy  : {joy_name}", (220, 225, 240)),
                (f"Map  : A=Btn[{a_btn}]  B=Btn[{b_btn}]  Packet=0x{pkt[0]:02X}", (170, 200, 255)),
                (f"Raw  : {raw_pressed if raw_pressed else '[]'}", (180, 180, 195)),
            ]
            y = 14
            for text, color in lines:
                screen.blit(font.render(text, True, color), (14, y))
                y += 26

            # Button badges
            badges = [
                ("UP", up),
                ("DN", down),
                ("LF", left),
                ("RT", right),
                ("A", btn_a),
                ("B", btn_b),
            ]
            bx = 14
            for label, active in badges:
                bg = (255, 205, 40) if (label == "A" and active) else (70, 200, 110) if active else (48, 52, 68)
                fg = (15, 15, 20) if active else (175, 180, 195)
                pygame.draw.rect(screen, bg, (bx, 128, 62, 36), border_radius=6)
                txt = font.render(label, True, fg)
                screen.blit(txt, (bx + (62 - txt.get_width()) // 2, 137))
                bx += 69

            if rebind_target is not None:
                hint = f"Press controller button for [{rebind_target}] (ESC cancel)..."
                hint_color = (255, 220, 80)
            else:
                hint = "F1: Bind A | F2: Bind B | Keys: Arrows/WASD + Z/Space=A"
                hint_color = (150, 155, 170)
            screen.blit(font_small.render(hint, True, hint_color), (14, 185))
            screen.blit(
                font_small.render("Keep this window open while playing on Nexys A7.", True, (115, 120, 135)),
                (14, 212),
            )

            pygame.display.flip()
            clock.tick(60)
    finally:
        if ser is not None and ser.is_open:
            try:
                ser.write(build_packet(0, 0, 0, 0, 0, 0))
            except serial.SerialException:
                pass
            ser.close()
        pygame.quit()

    return 0


if __name__ == "__main__":
    sys.exit(main())
