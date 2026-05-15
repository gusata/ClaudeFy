import os
import sys
import json
import shutil
import winreg
import pystray
from PIL import Image, ImageDraw

# ── Paths ────────────────────────────────────────────────────────────────────
APP_DIR         = os.path.join(os.environ["APPDATA"], "Claude Notifier")
PAUSE_FLAG      = os.path.join(APP_DIR, ".paused")
LOG_FILE        = os.path.join(APP_DIR, "token-usage.log")
PS_SCRIPT       = os.path.join(APP_DIR, "notify-tokens.ps1")
CLAUDE_SETTINGS = os.path.join(os.environ["USERPROFILE"], ".claude", "settings.json")
APP_NAME        = "Claude Notifier"
STARTUP_REG     = r"Software\Microsoft\Windows\CurrentVersion\Run"


def bundle_dir() -> str:
    if getattr(sys, "frozen", False):
        return sys._MEIPASS          # type: ignore[attr-defined]
    return os.path.dirname(os.path.abspath(__file__))


# ── Setup / install ──────────────────────────────────────────────────────────

def setup():
    """Cria pasta do app, copia o script PS e configura o hook."""
    os.makedirs(APP_DIR, exist_ok=True)

    src = os.path.join(bundle_dir(), "notify-tokens.ps1")
    if os.path.exists(src):
        shutil.copy2(src, PS_SCRIPT)

    _configure_hook()


def _configure_hook():
    if not os.path.exists(CLAUDE_SETTINGS):
        return
    try:
        with open(CLAUDE_SETTINGS, "r", encoding="utf-8") as f:
            settings = json.load(f)

        cmd = f'powershell -NonInteractive -File "{PS_SCRIPT}"'

        settings.setdefault("hooks", {}).setdefault("Stop", [])

        # Remove entrada anterior (evita duplicatas em updates)
        settings["hooks"]["Stop"] = [
            h for h in settings["hooks"]["Stop"]
            if not any("notify-tokens" in hk.get("command", "")
                       for hk in h.get("hooks", []))
        ]

        settings["hooks"]["Stop"].append({
            "matcher": "",
            "hooks": [{"type": "command", "command": cmd}]
        })

        with open(CLAUDE_SETTINGS, "w", encoding="utf-8") as f:
            json.dump(settings, f, indent=2, ensure_ascii=False)
    except Exception:
        pass


def _remove_hook():
    if not os.path.exists(CLAUDE_SETTINGS):
        return
    try:
        with open(CLAUDE_SETTINGS, "r", encoding="utf-8") as f:
            settings = json.load(f)

        if "hooks" in settings and "Stop" in settings["hooks"]:
            settings["hooks"]["Stop"] = [
                h for h in settings["hooks"]["Stop"]
                if not any("notify-tokens" in hk.get("command", "")
                           for hk in h.get("hooks", []))
            ]

        with open(CLAUDE_SETTINGS, "w", encoding="utf-8") as f:
            json.dump(settings, f, indent=2, ensure_ascii=False)
    except Exception:
        pass


# ── Autostart (registro do Windows) ─────────────────────────────────────────

def _exe_path() -> str:
    return f'"{sys.executable}"' if getattr(sys, "frozen", False) \
        else f'"pythonw" "{os.path.abspath(__file__)}"'


def is_autostart() -> bool:
    try:
        key = winreg.OpenKey(winreg.HKEY_CURRENT_USER, STARTUP_REG, 0, winreg.KEY_READ)
        winreg.QueryValueEx(key, APP_NAME)
        winreg.CloseKey(key)
        return True
    except Exception:
        return False


def _set_autostart(enable: bool):
    try:
        key = winreg.OpenKey(winreg.HKEY_CURRENT_USER, STARTUP_REG, 0, winreg.KEY_SET_VALUE)
        if enable:
            winreg.SetValueEx(key, APP_NAME, 0, winreg.REG_SZ, _exe_path())
        else:
            winreg.DeleteValue(key, APP_NAME)
        winreg.CloseKey(key)
    except Exception:
        pass


# ── Estado ───────────────────────────────────────────────────────────────────

def is_paused() -> bool:
    return os.path.exists(PAUSE_FLAG)


# ── Icone ────────────────────────────────────────────────────────────────────

def make_icon(paused: bool) -> Image.Image:
    size = 64
    img  = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    bg = (110, 110, 110, 210) if paused else (99, 102, 241, 255)
    draw.ellipse([2, 2, size - 2, size - 2], fill=bg)

    if paused:
        draw.rectangle([18, 17, 27, 47], fill=(255, 255, 255, 255))
        draw.rectangle([37, 17, 46, 47], fill=(255, 255, 255, 255))
    else:
        draw.ellipse([18, 18, size - 18, size - 18], fill=(255, 255, 255, 220))

    return img


def _title(paused: bool) -> str:
    return f"Claude Notifier — {'Pausado' if paused else 'Ativo'}"


# ── Acoes do menu ─────────────────────────────────────────────────────────────

def on_toggle(icon: pystray.Icon, item):
    paused = is_paused()
    if paused:
        try:
            os.remove(PAUSE_FLAG)
        except FileNotFoundError:
            pass
    else:
        open(PAUSE_FLAG, "w").close()
    paused = not paused
    icon.icon  = make_icon(paused)
    icon.title = _title(paused)
    icon.update_menu()


def on_autostart(icon: pystray.Icon, item):
    _set_autostart(not is_autostart())
    icon.update_menu()


def on_open_log(icon: pystray.Icon, item):
    if os.path.exists(LOG_FILE):
        os.startfile(LOG_FILE)


def on_exit(icon: pystray.Icon, item):
    icon.stop()


# ── Labels dinamicos ─────────────────────────────────────────────────────────

def toggle_label(item) -> str:
    return "▶  Retomar notificacoes" if is_paused() else "⏸  Pausar notificacoes"


def autostart_label(item) -> str:
    return "✔  Iniciar com o Windows" if is_autostart() else "   Iniciar com o Windows"


# ── Main ─────────────────────────────────────────────────────────────────────

def main():
    setup()

    paused = is_paused()
    icon = pystray.Icon(
        name  = "claude-notifier",
        icon  = make_icon(paused),
        title = _title(paused),
        menu  = pystray.Menu(
            pystray.MenuItem(toggle_label,    on_toggle,    default=True),
            pystray.Menu.SEPARATOR,
            pystray.MenuItem(autostart_label, on_autostart),
            pystray.Menu.SEPARATOR,
            pystray.MenuItem("Abrir log de uso", on_open_log),
            pystray.Menu.SEPARATOR,
            pystray.MenuItem("Sair", on_exit),
        ),
    )
    icon.run()


if __name__ == "__main__":
    main()
