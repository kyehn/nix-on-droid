from __future__ import annotations

import pathlib
import sys
import time

APK = "https://f-droid.org/repo/com.termux.nix_188037.apk"
BOOTSTRAP_URL = "file:///data/local/tmp"
SCREENSHOTS_DIR = pathlib.Path("screenshots")


def screenshot(d, suffix: str = "") -> None:
    SCREENSHOTS_DIR.mkdir(exist_ok=True, parents=True)
    fname_base = SCREENSHOTS_DIR / f"{time.time():.3f}-{suffix}"
    d.ui.screenshot(f"{fname_base}.png")
    xml_content = d.ui.dump_hierarchy()
    pathlib.Path(f"{fname_base}.xml").write_text(xml_content, encoding="utf-8")
    print(f"screenshotted: {fname_base}.{{png,xml}}")


def wait_for(d, on_screen_text: str, timeout: int = 50, critical: bool = True) -> None:
    start = time.monotonic()
    last_displayed_time: int | None = None
    while (elapsed := time.monotonic() - start) < timeout:
        display_time = int(timeout - elapsed)
        if display_time != last_displayed_time:
            print(f"waiting for `{on_screen_text}`: {display_time}s...")
            sys.stdout.flush()
            last_displayed_time = display_time
        if on_screen_text in d.ui.dump_hierarchy():
            print(f"found: {on_screen_text} after {elapsed:.1f}s")
            return
        time.sleep(1.5)
    print(f"NOT FOUND: {on_screen_text} after {timeout}s")
    screenshot(d, suffix="error")
    if critical:
        sys.exit(1)


def run_cmd(d, cmd: str, wait: int = 1) -> None:
    d(f"input text {cmd!r}")
    d.ui.press("enter")
    time.sleep(wait)


def run(d):
    nod = d.app("com.termux.nix", url=APK)
    nod.permissions.allow_notifications()
    nod.launch()
    time.sleep(4)

    wait_for(d, "Bootstrap zipball location")
    screenshot(d, "bootstrap-prompt")

    d.ui(className="android.widget.EditText").set_text(BOOTSTRAP_URL)
    time.sleep(1)
    screenshot(d, "url-entered")

    d.ui(text="OK").click()
    screenshot(d, "ok-clicked")

    wait_for(d, "bash-", timeout=120)
    screenshot(d, "bootstrap-bash")

    run_cmd(
        d,
        "nix --extra-experimental-features nix-command --extra-experimental-features flakes flake new ~/.config/nix-on-droid/template --template github:kyehn/nix-on-droid",
    )
    wait_for(d, "template/nix-on-droid.nix")
    screenshot(d, "template-wrote")

    run_cmd(
        d,
        "nix --extra-experimental-features nix-command --extra-experimental-features flakes run nixpkgs#nixos-rebuild-ng -- switch --flake ~/.config/nix-on-droid/template#default --impure --accept-flake-config --show-trace --use-substitutes",
    )
    wait_for(d, "The new configuration is", timeout=600)
    screenshot(d, "new-configuration")

    time.sleep(15)

    wait_for(d, "bash-")
    screenshot(d, "new-configuration-complete")

    nod.stop()
    time.sleep(7)
    nod.launch()
    time.sleep(7)

    wait_for(d, "bash-")
    screenshot(d, "new-configuration-bash")

    run_cmd(d, "nix shell nixpkgs#fastfetch-unwrapped --command fastfetch")
    wait_for(d, "Terminal", timeout=120)
    screenshot(d, "fastfetch")

    run_cmd(
        d,
        "nix build --print-out-paths --impure nixpkgs#hello-go --rebuild && ./result/bin/hello-go",
    )
    wait_for(d, "Hello, world!", timeout=300)
    screenshot(d, "hello")

    print("test success")
    return nod
