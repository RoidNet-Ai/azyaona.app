#!/usr/bin/env python3
"""Drive the release APK on a GitHub emulator and capture store screenshots.

Proof covered: install, launch, people add/edit/delete, item add,
result, settings, Arabic UI, double-back-to-exit, launcher icon.
Screenshots land in store/screenshots-raw/<locale>/NN.png and proof
captures in store/proof/.
"""
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

PKG = "com.azyaona.app"
APK = "build/app/outputs/flutter-apk/app-release.apk"
RAW = "store/screenshots-raw"
PROOF = "store/proof"


def sh(*args, check=True, timeout=120):
    print("+", " ".join(args), flush=True)
    result = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
    if result.stdout.strip():
        print(result.stdout.strip()[:2000])
    if result.stderr.strip():
        print("stderr:", result.stderr.strip()[:1000])
    if check and result.returncode != 0:
        raise SystemExit(f"command failed {args} rc={result.returncode}")
    return result


def adb(*args, **kwargs):
    return sh("adb", *args, **kwargs)


def wait_device():
    adb("wait-for-device", timeout=180)
    for _ in range(60):
        out = adb("shell", "getprop", "sys.boot_completed", check=False).stdout.strip()
        if out == "1":
            print("BOOT_COMPLETED")
            return
        time.sleep(3)
    raise SystemExit("emulator did not finish booting")


def dump_ui():
    adb("shell", "uiautomator", "dump", "/sdcard/window_dump.xml", check=False)
    adb("pull", "/sdcard/window_dump.xml", "/tmp/window_dump.xml", check=False)
    try:
        return open("/tmp/window_dump.xml", encoding="utf-8", errors="ignore").read()
    except OSError:
        return ""


def nodes(xml_text):
    found = []
    try:
        root = ET.fromstring(xml_text)
    except ET.ParseError:
        return found
    for node in root.iter("node"):
        text = node.get("text") or ""
        desc = node.get("content-desc") or ""
        bounds = node.get("bounds") or ""
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds)
        if not m:
            continue
        x1, y1, x2, y2 = (int(v) for v in m.groups())
        found.append(
            {
                "text": text,
                "desc": desc,
                "cx": (x1 + x2) // 2,
                "cy": (y1 + y2) // 2,
                "bounds": (x1, y1, x2, y2),
            }
        )
    return found


def find_text(label, exact=False, timeout=25):
    deadline = time.time() + timeout
    last = []
    while time.time() < deadline:
        last = nodes(dump_ui())
        for node in last:
            for value in (node["text"], node["desc"]):
                matched = (
                    value == label or value.endswith("\n" + label)
                ) if exact else (label in value)
                if matched:
                    return node
        time.sleep(1.5)
    texts = sorted({n["text"] for n in last if n["text"]})
    descs = sorted({n["desc"] for n in last if n["desc"]})
    try:
        capture(os.path.join(PROOF, "failure.png"))
    except Exception:
        pass
    raise SystemExit(
        f"text not found: {label!r}; visible={texts[:40]} desc={descs[:40]}"
    )


def tap_text(label, exact=False, timeout=25):
    node = find_text(label, exact=exact, timeout=timeout)
    print(f"TAP {label!r} at {node['cx']},{node['cy']}")
    adb("shell", "input", "tap", str(node["cx"]), str(node["cy"]))
    time.sleep(1.2)
    return node


def edit_text_nodes():
    found = []
    try:
        root = ET.fromstring(dump_ui())
    except ET.ParseError:
        return found
    for node in root.iter("node"):
        if "EditText" in (node.get("class") or ""):
            m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds") or "")
            if m:
                x1, y1, x2, y2 = (int(v) for v in m.groups())
                found.append(((x1 + x2) // 2, (y1 + y2) // 2))
    return found


def tap_edit_text(index):
    for _ in range(10):
        fields = edit_text_nodes()
        if len(fields) > index:
            x, y = fields[index]
            print(f"TAP edit field {index} at {x},{y}")
            tap_xy(x, y, wait=0.8)
            return
        time.sleep(1.0)
    raise SystemExit(f"edit field {index} not found")


def tap_first_edit_text():
    tap_edit_text(0)


def tap_text_scrolling(label, exact=False, tries=5):
    for attempt in range(tries):
        try:
            return tap_text(label, exact=exact, timeout=6)
        except SystemExit:
            if attempt == tries - 1:
                raise
            swipe_up()
    raise SystemExit(f"unreachable {label}")


def tap_row_action(name, action):
    for attempt in range(5):
        all_nodes = nodes(dump_ui())
        name_nodes = [
            n
            for n in all_nodes
            if n["text"] == name
            or n["desc"] == name
            or n["desc"].endswith("\n" + name)
        ]
        action_nodes = [
            n for n in all_nodes if n["text"] == action or n["desc"] == action
        ]
        if name_nodes and action_nodes:
            target_name = name_nodes[0]
            target = min(
                action_nodes, key=lambda n: abs(n["cy"] - target_name["cy"])
            )
            print(
                f"TAP row action {action!r} for {name!r} at {target['cx']},{target['cy']}"
            )
            tap_xy(target["cx"], target["cy"], wait=1.2)
            return
        swipe_up()
    raise SystemExit(f"row action not found {name} {action}")


def tap_xy(x, y, wait=1.0):
    adb("shell", "input", "tap", str(x), str(y))
    time.sleep(wait)


def swipe_up():
    adb("shell", "input", "swipe", "540", "1800", "540", "700", "350")
    time.sleep(1.0)


def screen_size():
    out = adb("shell", "wm", "size").stdout
    m = re.search(r"(\d+)x(\d+)", out)
    return (int(m.group(1)), int(m.group(2))) if m else (1080, 2400)


def capture(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    adb("shell", "screencap", "-p", "/sdcard/shot.png")
    adb("pull", "/sdcard/shot.png", path)
    print("CAPTURE", path, os.path.getsize(path))
    assert os.path.getsize(path) > 20000, f"screenshot too small {path}"


def type_text(text):
    # adb input text cannot send Arabic reliably; names here are Latin.
    adb("shell", "input", "text", text.replace(" ", "%s"))
    time.sleep(0.6)


def launch():
    adb(
        "shell",
        "monkey",
        "-p",
        PKG,
        "-c",
        "android.intent.category.LAUNCHER",
        "1",
        check=False,
    )
    time.sleep(4)


def pid():
    out = adb("shell", "pidof", PKG, check=False).stdout.strip()
    return out


def capture_locale(locale, labels):
    """Capture 8 screens. labels maps screen keys to visible text."""
    out_dir = os.path.join(RAW, locale)
    os.makedirs(out_dir, exist_ok=True)

    # 01 people step
    find_text(labels["people_title"])
    capture(os.path.join(out_dir, "01.png"))

    # 02 add person dialog
    tap_text(labels["add_person"], exact=True)
    find_text(labels["cancel"], exact=True)
    capture(os.path.join(out_dir, "02.png"))
    tap_text(labels["cancel"], exact=True)

    # 03 items step
    tap_text(labels["next"], exact=True)
    find_text(labels["items_title"])
    capture(os.path.join(out_dir, "03.png"))

    # 04 add item dialog
    tap_text_scrolling(labels["add_item"], exact=True)
    find_text(labels["cancel"], exact=True)
    capture(os.path.join(out_dir, "04.png"))
    tap_text(labels["cancel"], exact=True)

    # 05 result step
    tap_text(labels["next"], exact=True)
    find_text(labels["result_title"])
    capture(os.path.join(out_dir, "05.png"))

    # 06 settlements (scroll down)
    swipe_up()
    capture(os.path.join(out_dir, "06.png"))

    # 07 settings
    try:
        tap_text(labels["settings"], exact=True, timeout=8)
    except SystemExit:
        width, _ = screen_size()
        tap_xy(width - 70, 230, wait=1.5)  # settings gear in the app bar
    find_text(labels["settings"])
    capture(os.path.join(out_dir, "07.png"))
    adb("shell", "input", "keyevent", "4")  # back to home
    time.sleep(1.5)

    # 08 back on people step with edit/delete actions
    tap_text(labels["step_people"])
    find_text(labels["people_title"])
    find_text(labels["edit"], exact=True)
    find_text(labels["delete"], exact=True)
    capture(os.path.join(out_dir, "08.png"))
    print("LOCALE_CAPTURE_OK", locale)


EN = {
    "people_title": "Who is sharing?",
    "add_person": "Add person",
    "person_name": "Person name",
    "cancel": "Cancel",
    "next": "Next",
    "items_title": "What did you buy?",
    "add_item": "Add item",
    "item_name": "Item name",
    "result_title": "Who pays whom?",
    "settings": "Settings",
    "step_people": "1. People",
    "edit": "Edit",
    "delete": "Delete",
}

AR = {
    "people_title": "من يشارك في الفاتورة؟",
    "add_person": "إضافة شخص",
    "person_name": "اسم الشخص",
    "cancel": "إلغاء",
    "next": "التالي",
    "items_title": "ماذا اشتريتم؟",
    "add_item": "إضافة بند",
    "item_name": "اسم البند",
    "result_title": "من يدفع لمن؟",
    "settings": "الإعدادات",
    "step_people": "1. الأشخاص",
    "edit": "تعديل",
    "delete": "حذف",
}


def functional_proof():
    """Add, edit and delete a person; add an item; check the result."""
    # Add person Nour.
    tap_text("Add person", exact=True)
    find_text("Cancel", exact=True)
    tap_first_edit_text()
    type_text("Nour")
    tap_text("Save", exact=True)
    find_text("Nour", exact=True)
    print("PROOF add person ok")

    # Edit Nour -> Noura using the Edit button on her own row.
    tap_row_action("Nour", "Edit")
    find_text("Cancel", exact=True)
    tap_first_edit_text()
    adb("shell", "input", "keyevent", "123")  # move end
    type_text("a")
    tap_text("Save", exact=True)
    find_text("Noura", exact=True)
    print("PROOF edit person ok")

    # Delete Noura with confirmation.
    tap_row_action("Noura", "Delete")
    find_text("Delete this person?")
    capture(os.path.join(PROOF, "delete-confirm.png"))
    tap_text("Delete", exact=True)
    time.sleep(1.0)
    remaining = [n["text"] for n in nodes(dump_ui())] + [
        n["desc"] for n in nodes(dump_ui())
    ]
    assert not any(
        value == "Noura" or value.endswith("\nNoura") for value in remaining
    ), "person was not deleted"
    print("PROOF delete person ok")

    # Add item Coffee 9.00.
    tap_text("Next", exact=True)
    find_text("What did you buy?")
    tap_text_scrolling("Add item", exact=True)
    find_text("Cancel", exact=True)
    tap_first_edit_text()
    type_text("Coffee")
    tap_edit_text(1)
    type_text("9")
    tap_text("Save", exact=True)
    # Coffee is the last item; scroll until it is visible.
    for _ in range(4):
        try:
            find_text("Coffee", timeout=5)
            break
        except SystemExit:
            swipe_up()
    else:
        raise SystemExit("Coffee item not visible after adding")
    print("PROOF add item ok")

    # Result shows settlements.
    tap_text("Next", exact=True)
    find_text("Who pays whom?")
    swipe_up()
    find_text("pays")
    capture(os.path.join(PROOF, "result-settlements.png"))
    print("PROOF result ok")

    # Back steps back through the wizard, never exits.
    adb("shell", "input", "keyevent", "4")
    time.sleep(1.2)
    find_text("What did you buy?")
    adb("shell", "input", "keyevent", "4")
    time.sleep(1.2)
    find_text("Who is sharing?")
    assert pid(), "app exited while stepping back"
    print("PROOF wizard back ok")


def double_back_proof():
    assert pid(), "app not running before double-back proof"
    adb("shell", "input", "keyevent", "4")
    time.sleep(0.8)
    find_text("Press back again to exit", timeout=10)
    capture(os.path.join(PROOF, "double-back-notice.png"))
    assert pid(), "app exited on first back press"
    print("PROOF first back stays with notice")
    # The notice check above takes longer than the 2 second window, so
    # let it expire, then do a real quick double press.
    time.sleep(2.3)
    adb("shell", "input", "keyevent", "4")
    time.sleep(0.4)
    adb("shell", "input", "keyevent", "4")
    time.sleep(2.0)
    # Android may keep the process cached after the activity finishes,
    # so exit is proven by the resumed activity no longer being ours.
    out = adb("shell", "dumpsys", "activity", "activities", check=False).stdout
    resumed = [
        line.strip()
        for line in out.splitlines()
        if "ResumedActivity" in line or "topResumedActivity" in line
    ]
    print("RESUMED_AFTER_EXIT", resumed[:3])
    assert resumed and all(PKG not in line for line in resumed), (
        "app activity still resumed after second back press"
    )
    print("PROOF second back exits")


def launcher_proof():
    adb("shell", "input", "keyevent", "3")  # home
    time.sleep(1.5)
    capture(os.path.join(PROOF, "launcher-home.png"))
    swipe_up()
    time.sleep(1.5)
    # Type in the app drawer search if present; ignore failures.
    adb("shell", "input", "text", "Bill", check=False)
    time.sleep(2.0)
    capture(os.path.join(PROOF, "launcher-icon.png"))
    print("PROOF launcher captured")


def main():
    os.makedirs(PROOF, exist_ok=True)
    wait_device()
    print("SCREEN", screen_size())
    adb("install", "-r", APK, timeout=300)
    print("INSTALL_OK")
    adb("shell", "pm", "clear", PKG, check=False)
    launch()
    assert pid(), "app did not start"
    find_text("Bill Splitter")
    capture(os.path.join(PROOF, "launch.png"))
    print("LAUNCH_OK pid", pid())

    capture_locale("en-US", EN)
    functional_proof()
    double_back_proof()

    # Relaunch and switch to Arabic for the Arabic screenshot set.
    launch()
    assert pid(), "app did not relaunch"
    find_text("Who is sharing?")
    tap_text("العربية", exact=True)
    find_text(AR["people_title"])
    capture_locale("ar", AR)
    print("ARABIC_OK")

    launcher_proof()

    logcat = adb("logcat", "-d", check=False, timeout=60).stdout
    fatal = [
        line
        for line in logcat.splitlines()
        if "FATAL EXCEPTION" in line and PKG in line
    ]
    print("FATAL_LINES", len(fatal))
    for line in fatal[:10]:
        print(line)
    assert not fatal, "fatal exception in logcat"
    print("EMU_PROOF_ALL_OK")


if __name__ == "__main__":
    main()
