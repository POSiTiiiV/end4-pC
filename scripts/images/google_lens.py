#!/usr/bin/env python3
"""Search an image with Google Lens in the default browser: writes a small local page that posts the image to
Lens itself, so the search belongs to the browser (a link from an upload made elsewhere opens as
"Expired visual search"), and no file host is involved. The page is deleted a minute later.

Usage: google_lens.py IMAGE [--no-open]   (--no-open: only write the page and print its path, for testing)
"""
import base64, os, subprocess, sys, time

LENS = "https://lens.google.com/v3/upload?hl=en&re=df&ep=gisbubb&stcs={}"
PAGE = """<!doctype html><meta charset="utf-8"><title>Google Lens</title>
<form id="f" method="post" enctype="multipart/form-data" action="{action}"><input type="file" name="encoded_image" id="i"></form>
<script>
const bytes = Uint8Array.from(atob("{data}"), c => c.charCodeAt(0));
const dt = new DataTransfer();
dt.items.add(new File([bytes], "snip.png", {{ type: "image/png" }}));
document.getElementById("i").files = dt.files;
document.getElementById("f").submit();
</script>
"""


def main(argv):
    if len(argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    with open(argv[1], "rb") as f:
        data = base64.b64encode(f.read()).decode()
    folder = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
    path = os.path.join(folder, f"quickshell-lens-{os.getpid()}.html")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)  # the snip is private
    with os.fdopen(fd, "w") as f:
        f.write(PAGE.format(action=LENS.format(int(time.time() * 1000)), data=data))
    if "--no-open" in argv:
        print(path)
        return 0
    subprocess.run(["xdg-open", path], check=True)
    # the browser reads the page right away; remove it (and the snip it holds) later, in the background
    subprocess.Popen(["sh", "-c", 'sleep 60; rm -f "$1"', "sh", path], start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
