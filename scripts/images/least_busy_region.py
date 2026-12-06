#!/usr/bin/env python3
# Disclaimer: This script was ai-generated and went through minimal revision.

import hashlib
import os
os.environ["OPENCV_LOG_LEVEL"] = "SILENT"
import cv2
import numpy as np
# OpenCL's first-use setup (for the face cascades) takes longer than the whole layout without it
cv2.ocl.setUseOpenCL(False)
import argparse
import json
import random

def center_crop(img, target_w, target_h):
    h, w = img.shape[:2]
    if w == target_w and h == target_h:
        return img
    x1 = max(0, (w - target_w) // 2)
    y1 = max(0, (h - target_h) // 2)
    x2 = x1 + target_w
    y2 = y1 + target_h
    return img[y1:y2, x1:x2]

def find_least_busy_region(image_path, region_width=300, region_height=200, screen_width=None, screen_height=None, verbose=False, stride=2, screen_mode="fill", horizontal_padding=50, vertical_padding=50, busiest=False):
    img = cv2.imread(image_path, cv2.IMREAD_GRAYSCALE)
    if img is None:
        raise FileNotFoundError(f"Image not found: {image_path}")
    orig_h, orig_w = img.shape
    scale = 1.0
    if screen_width is not None and screen_height is not None:
        scale_w = screen_width / orig_w
        scale_h = screen_height / orig_h
        if screen_mode == "fill":
            scale = max(scale_w, scale_h)
        else:
            scale = min(scale_w, scale_h)
        new_w = int(orig_w * scale)
        new_h = int(orig_h * scale)
        if verbose:
            print(f"Scaling image from {orig_w}x{orig_h} to {new_w}x{new_h} (scale: {scale:.3f}, mode: {screen_mode})")
        img = cv2.resize(img, (new_w, new_h), interpolation=cv2.INTER_LANCZOS4)
        img = center_crop(img, screen_width, screen_height)
        if verbose:
            print(f"Cropped image to {screen_width}x{screen_height}")
    else:
        if verbose:
            print(f"Using original image size: {orig_w}x{orig_h}")
    arr = img.astype(np.float64)
    h, w = arr.shape
    # Validate & adjust stride
    stride = max(1, int(stride) if stride else 1)
    # Adjust region size if it does not fit given padding
    if horizontal_padding * 2 >= w or vertical_padding * 2 >= h:
        # Reduce padding to fit at least a 1x1 region
        horizontal_padding = max(0, min(horizontal_padding, (w - 1) // 2))
        vertical_padding = max(0, min(vertical_padding, (h - 1) // 2))
    max_region_w = w - 2 * horizontal_padding
    max_region_h = h - 2 * vertical_padding
    if max_region_w <= 0 or max_region_h <= 0:
        raise ValueError("Image too small for the specified padding.")
    if region_width > max_region_w:
        if verbose:
            print(f"Requested region_width {region_width} too large; clamping to {max_region_w}")
        region_width = max_region_w
    if region_height > max_region_h:
        if verbose:
            print(f"Requested region_height {region_height} too large; clamping to {max_region_h}")
        region_height = max_region_h
    # Use OpenCV's integral for fast computation
    integral = cv2.integral(arr, sdepth=cv2.CV_64F)[1:,1:]
    integral_sq = cv2.integral(arr**2, sdepth=cv2.CV_64F)[1:,1:]
    def region_sum(ii, x1, y1, x2, y2):
        # Assume bounds have been checked before calling
        total = ii[y2, x2]
        if x1 > 0:
            total -= ii[y2, x1-1]
        if y1 > 0:
            total -= ii[y1-1, x2]
        if x1 > 0 and y1 > 0:
            total += ii[y1-1, x1-1]
        return total
    min_var = None
    max_var = None
    min_coords = (horizontal_padding, vertical_padding)
    max_coords = (horizontal_padding, vertical_padding)
    area = region_width * region_height
    x_start = horizontal_padding
    y_start = vertical_padding
    x_end = w - region_width - horizontal_padding + 1
    y_end = h - region_height - vertical_padding + 1
    if x_end < x_start:
        x_end = x_start
    if y_end < y_start:
        y_end = y_start
    for y in range(y_start, y_end + 1, stride):
        for x in range(x_start, x_end + 1, stride):
            x1, y1 = x, y
            x2, y2 = x + region_width - 1, y + region_height - 1
            if x2 >= w or y2 >= h:
                continue  # Skip out-of-bounds window
            s = region_sum(integral, x1, y1, x2, y2)
            s2 = region_sum(integral_sq, x1, y1, x2, y2)
            mean = s / area
            var = (s2 / area) - (mean ** 2)
            if (min_var is None) or (var < min_var):
                min_var = var
                min_coords = (x, y)
            if (max_var is None) or (var > max_var):
                max_var = var
                max_coords = (x, y)
    if busiest:
        return max_coords, max_var
    else:
        return min_coords, min_var

def find_largest_region(image_path, screen_width=None, screen_height=None, verbose=False, stride=2, screen_mode="fill", threshold=100.0, aspect_ratio=1.0, horizontal_padding=50, vertical_padding=50):
    img = cv2.imread(image_path, cv2.IMREAD_GRAYSCALE)
    if img is None:
        raise FileNotFoundError(f"Image not found: {image_path}")
    orig_h, orig_w = img.shape
    # ...existing scaling logic...
    scale = 1.0
    if screen_width is not None and screen_height is not None:
        scale_w = screen_width / orig_w
        scale_h = screen_height / orig_h
        if screen_mode == "fill":
            scale = max(scale_w, scale_h)
        else:
            scale = min(scale_w, scale_h)
        new_w = int(orig_w * scale)
        new_h = int(orig_h * scale)
        if verbose:
            print(f"Scaling image from {orig_w}x{orig_h} to {new_w}x{new_h} (scale: {scale:.3f}, mode: {screen_mode})")
        img = cv2.resize(img, (new_w, new_h), interpolation=cv2.INTER_LANCZOS4)
        img = center_crop(img, screen_width, screen_height)
        if verbose:
            print(f"Cropped image to {screen_width}x{screen_height}")
    else:
        if verbose:
            print(f"Using original image size: {orig_w}x{orig_h}")
    arr = img.astype(np.float64)
    h, w = arr.shape
    stride = max(1, int(stride) if stride else 1)
    threshold = max(0.0, float(threshold))
    # Adjust padding if image too small
    if horizontal_padding * 2 >= w or vertical_padding * 2 >= h:
        horizontal_padding = max(0, min(horizontal_padding, (w - 1) // 2))
        vertical_padding = max(0, min(vertical_padding, (h - 1) // 2))
    # Use OpenCV's integral for fast computation
    integral = cv2.integral(arr, sdepth=cv2.CV_64F)[1:,1:]
    integral_sq = cv2.integral(arr**2, sdepth=cv2.CV_64F)[1:,1:]
    def region_sum(ii, x1, y1, x2, y2):
        total = ii[y2, x2]
        if x1 > 0:
            total -= ii[y2, x1-1]
        if y1 > 0:
            total -= ii[y1-1, x2]
        if x1 > 0 and y1 > 0:
            total += ii[y1-1, x1-1]
        return total
    min_size = 10
    # Determine maximum feasible size respecting padding
    effective_w = w - 2 * horizontal_padding
    effective_h = h - 2 * vertical_padding
    if effective_w <= 0 or effective_h <= 0:
        return None, (0, 0), None
    # Largest square-ish dimension given aspect ratio and effective space
    if aspect_ratio >= 1.0:
        max_size = min(effective_h, int(effective_w / aspect_ratio))
    else:
        max_size = min(int(effective_h * aspect_ratio), effective_w)
    if max_size < min_size:
        min_size = 1
        max_size = max(1, max_size)
    best = None
    while min_size <= max_size:
        mid = (min_size + max_size) // 2
        if aspect_ratio >= 1.0:
            region_h = mid
            region_w = int(round(mid * aspect_ratio))
        else:
            region_w = mid
            region_h = int(round(mid / aspect_ratio if aspect_ratio != 0 else mid))
        if region_w <= 0 or region_h <= 0:
            break
        if region_w > effective_w or region_h > effective_h:
            max_size = mid - 1
            continue
        found = False
        x_start = horizontal_padding
        y_start = vertical_padding
        x_end = w - region_w - horizontal_padding
        y_end = h - region_h - vertical_padding
        for y in range(y_start, y_end + 1, stride):
            for x in range(x_start, x_end + 1, stride):
                x1, y1 = x, y
                x2, y2 = x + region_w - 1, y + region_h - 1
                if x2 >= w or y2 >= h:
                    continue
                s = region_sum(integral, x1, y1, x2, y2)
                s2 = region_sum(integral_sq, x1, y1, x2, y2)
                area = region_w * region_h
                mean = s / area
                var = (s2 / area) - (mean ** 2)
                if var <= threshold:
                    found = True
                    best = (x, y, region_w, region_h, var)
                    break
            if found:
                break
        if found:
            min_size = mid + 1
        else:
            max_size = mid - 1
    if best:
        x, y, region_w, region_h, var = best
        center_x = x + region_w // 2
        center_y = y + region_h // 2
        return (center_x, center_y), (region_w, region_h), var
    else:
        return None, (0, 0), None

def draw_region(image_path, coords, region_width=300, region_height=200, output_path='output.png', screen_width=None, screen_height=None, screen_mode="fill"):
    img = cv2.imread(image_path)
    if img is None:
        raise FileNotFoundError(f"Image not found: {image_path}")
    orig_h, orig_w = img.shape[:2]
    if screen_width is not None and screen_height is not None:
        scale_w = screen_width / orig_w
        scale_h = screen_height / orig_h
        if screen_mode == "fill":
            scale = max(scale_w, scale_h)
        else:
            scale = min(scale_w, scale_h)
        new_w = int(orig_w * scale)
        new_h = int(orig_h * scale)
        img = cv2.resize(img, (new_w, new_h), interpolation=cv2.INTER_LANCZOS4)
        img = center_crop(img, screen_width, screen_height)
    x, y = coords
    cv2.rectangle(img, (x, y), (x+region_width-1, y+region_height-1), (0,0,255), 3)
    cv2.imwrite(output_path, img)
    # print removed for quieter operation

def draw_largest_region(image_path, center, size, output_path='output.png', screen_width=None, screen_height=None, screen_mode="fill"):
    img = cv2.imread(image_path)
    if img is None:
        raise FileNotFoundError(f"Image not found: {image_path}")
    orig_h, orig_w = img.shape[:2]
    if screen_width is not None and screen_height is not None:
        scale_w = screen_width / orig_w
        scale_h = screen_height / orig_h
        if screen_mode == "fill":
            scale = max(scale_w, scale_h)
        else:
            scale = min(scale_w, scale_h)
        new_w = int(orig_w * scale)
        new_h = int(orig_h * scale)
        img = cv2.resize(img, (new_w, new_h), interpolation=cv2.INTER_LANCZOS4)
        img = center_crop(img, screen_width, screen_height)
    cx, cy = center
    region_w, region_h = size
    x1 = cx - region_w // 2
    y1 = cy - region_h // 2
    x2 = cx + region_w // 2 - 1
    y2 = cy + region_h // 2 - 1
    cv2.rectangle(img, (x1, y1), (x2, y2), (255,0,0), 3)
    cv2.imwrite(output_path, img)
    # print removed for quieter operation

def get_dominant_color(image_path, x, y, w, h, screen_width=None, screen_height=None, screen_mode="fill"):
    img = cv2.imread(image_path)
    if img is None:
        raise FileNotFoundError(f"Image not found: {image_path}")
    orig_h, orig_w = img.shape[:2]
    if screen_width is not None and screen_height is not None:
        scale_w = screen_width / orig_w
        scale_h = screen_height / orig_h
        if screen_mode == "fill":
            scale = max(scale_w, scale_h)
        else:
            scale = min(scale_w, scale_h)
        new_w = int(orig_w * scale)
        new_h = int(orig_h * scale)
        img = cv2.resize(img, (new_w, new_h), interpolation=cv2.INTER_LANCZOS4)
        img = center_crop(img, screen_width, screen_height)
    # Ensure region is within bounds
    x = max(0, x)
    y = max(0, y)
    w = max(1, min(w, img.shape[1] - x))
    h = max(1, min(h, img.shape[0] - y))
    region = img[y:y+h, x:x+w]
    if region.size == 0 or region.shape[0] == 0 or region.shape[1] == 0:
        return [0, 0, 0]
    region = region.reshape((-1, 3))
    # Filter out black pixels (optional, improves accuracy for some images)
    non_black = region[np.any(region > 10, axis=1)]
    if non_black.shape[0] == 0:
        non_black = region
    region = np.float32(non_black)
    if region.shape[0] < 3:
        return [int(x) for x in np.mean(region, axis=0)]
    # K-means to find dominant color
    criteria = (cv2.TERM_CRITERIA_EPS + cv2.TERM_CRITERIA_MAX_ITER, 10, 1.0)
    K = min(3, region.shape[0])
    _, labels, centers = cv2.kmeans(region, K, None, criteria, 10, cv2.KMEANS_RANDOM_CENTERS)
    counts = np.bincount(labels.flatten())
    dominant = centers[np.argmax(counts)]
    # Reverse from BGR to RGB
    return [int(x) for x in reversed(dominant)]

def main():
    parser = argparse.ArgumentParser(description="Find least busy region in an image and output a JSON. Made for determining a suitable position for a wallpaper widget.")
    parser.add_argument("image_path", help="Path to the input image")
    parser.add_argument("--width", type=int, default=300, help="Region width")
    parser.add_argument("--height", type=int, default=200, help="Region height")
    parser.add_argument("-v", "--visual-output", action="store_true", help="Output image with rectangle")
    parser.add_argument("--screen-width", type=int, default=1920, help="Screen width for wallpaper scaling")
    parser.add_argument("--screen-height", type=int, default=1080, help="Screen height for wallpaper scaling")
    parser.add_argument("--stride", type=int, default=10, help="Step size for sliding window (higher is faster, less precise)")
    parser.add_argument("--screen-mode", choices=["fill", "fit"], default="fill", help="Wallpaper scaling mode: 'fill' (default) or 'fit'")
    parser.add_argument("--verbose", action="store_true", help="Print verbose output")
    parser.add_argument("-l", "--largest-region", action="store_true", help="Find the largest region under the variance threshold and output its center")
    parser.add_argument("-t", "--variance-threshold", type=float, default=1000.0, help="Variance threshold for largest region mode")
    parser.add_argument("--aspect-ratio", type=float, default=1.78, help="Aspect ratio (width/height) for largest region mode")
    parser.add_argument("--horizontal-padding", "-hp", type=int, default=50, help="Minimum horizontal distance from region to image edge")
    parser.add_argument("--vertical-padding", "-vp", type=int, default=50, help="Minimum vertical distance from region to image edge")
    parser.add_argument("--busiest", action="store_true", help="Find the busiest region instead of the least busy")
    args = parser.parse_args()

    if args.largest_region:
        center, size, var = find_largest_region(
            args.image_path,
            screen_width=args.screen_width,
            screen_height=args.screen_height,
            verbose=args.verbose,
            stride=args.stride,
            screen_mode=args.screen_mode,
            threshold=args.variance_threshold,
            aspect_ratio=args.aspect_ratio,
            horizontal_padding=args.horizontal_padding,
            vertical_padding=args.vertical_padding
        )
        if center:
            if args.visual_output:
                draw_largest_region(args.image_path, center, size, screen_width=args.screen_width, screen_height=args.screen_height, screen_mode=args.screen_mode)
            # Extract dominant color
            cx, cy = center
            region_w, region_h = size
            x1 = cx - region_w // 2
            y1 = cy - region_h // 2
            dominant_color = get_dominant_color(
                args.image_path, x1, y1, region_w, region_h,
                screen_width=args.screen_width, screen_height=args.screen_height, screen_mode=args.screen_mode
            )
            dominant_color_hex = '#{:02x}{:02x}{:02x}'.format(*dominant_color)
            print(json.dumps({
                "center_x": center[0],
                "center_y": center[1],
                "width": size[0],
                "height": size[1],
                "variance": var,
                "dominant_color": dominant_color_hex
            }))
        else:
            print(json.dumps({"error": "No region found under the threshold."}))
        return

    coords, variance = find_least_busy_region(
        args.image_path,
        region_width=args.width,
        region_height=args.height,
        screen_width=args.screen_width,
        screen_height=args.screen_height,
        verbose=args.verbose,
        stride=args.stride,
        screen_mode=args.screen_mode,
        horizontal_padding=args.horizontal_padding,
        vertical_padding=args.vertical_padding,
        busiest=args.busiest
    )
    if args.visual_output:
        draw_region(args.image_path, coords, region_width=args.width, region_height=args.height, screen_width=args.screen_width, screen_height=args.screen_height, screen_mode=args.screen_mode)
    # Output JSON with center point
    center_x = coords[0] + args.width // 2
    center_y = coords[1] + args.height // 2
    dominant_color = get_dominant_color(
        args.image_path, coords[0], coords[1], args.width, args.height,
        screen_width=args.screen_width, screen_height=args.screen_height, screen_mode=args.screen_mode
    )
    dominant_color_hex = '#{:02x}{:02x}{:02x}'.format(*dominant_color)
    print(json.dumps({
        "center_x": center_x,
        "center_y": center_y,
        "width": args.width,
        "height": args.height,
        "variance": variance,
        "dominant_color": dominant_color_hex
    }))

def subject_mask(color):
    """Where the picture's subject is, 0..1, at 320 px wide: people (a face, its hair and the body below it) and,
    weaker, what stands out (spectral residual saliency, e.g. a moon). A person is often calmer than the
    background (skin, a plain top before a bookshelf), so busyness alone would put widgets on them."""
    w = 320
    h = max(1, round(color.shape[0] * w / color.shape[1]))
    small = cv2.resize(color, (w, h), interpolation=cv2.INTER_AREA)
    gray = cv2.cvtColor(small, cv2.COLOR_BGR2GRAY)
    eq = cv2.equalizeHist(gray)
    skin = cv2.inRange(cv2.cvtColor(small, cv2.COLOR_BGR2YCrCb), (0, 133, 77), (255, 173, 127)) > 0
    # black and white or tinted
    mono = skin.mean() < 0.02
    cascade = lambda name: cv2.CascadeClassifier(os.path.join(cv2.data.haarcascades, name))
    front, profile = cascade("haarcascade_frontalface_default.xml"), cascade("haarcascade_profileface.xml")
    faces = []
    # tilted heads too (posed photos)
    for angle in (0, 22, -22, 45, -45):
        rot = cv2.getRotationMatrix2D((w / 2, h / 2), angle, 1)
        img = cv2.warpAffine(eq, rot, (w, h), borderMode=cv2.BORDER_REPLICATE) if angle else eq
        back = cv2.invertAffineTransform(rot)
        for casc, flip in [(front, False)] + ([(profile, False), (profile, True)] if abs(angle) < 30 else []):
            found, votes = casc.detectMultiScale2(cv2.flip(img, 1) if flip else img, 1.15, 2, minSize=(18, 18))
            for (x, y, fw, fh), n in zip(found, votes):
                cx = w - x - fw / 2 if flip else x + fw / 2
                cx, cy = back @ (cx, y + fh / 2, 1)
                q = fw // 4
                middle = skin[max(0, int(cy) - q):int(cy) + q, max(0, int(cx) - q):int(cx) + q]
                # false faces (clouds, foliage, fabric) are rarely skin-coloured in the middle; in a picture with
                # hardly any skin tones, a face must be clearly skin-coloured or one of the surest (tilted ones turn
                # up more false faces)
                skin_ok = middle.size and middle.mean() >= (0.6 if mono else 0.3)
                if skin_ok or (mono and n >= (6 if abs(angle) < 30 else 7)):
                    faces.append((cx, cy, fw))
    mask = np.zeros((h, w), np.float32)
    # the body below a face: shoulders and hair about four face widths wide, down to the bottom; weaker, so the
    # face is avoided first
    for cx, cy, fw in faces:
        cv2.rectangle(mask, (int(cx - 2 * fw), int(cy + fw / 2)), (int(cx + 2 * fw), h), 0.6, -1)
    near = np.zeros((h, w), np.uint8)
    for cx, cy, fw in faces:
        cv2.circle(near, (int(cx), int(cy)), int(3 * fw), 1, -1)
    # arms and hands: skin around a face (posed hands at the cheek, raised arms)
    mask[(near > 0) & skin] = 0.6
    for cx, cy, fw in faces:
        cv2.ellipse(mask, (int(cx), int(cy - fw / 10)), (int(fw * 0.9), int(fw * 1.1)), 0, 0, 360, 1.0, -1)
    ok, sal = cv2.saliency.StaticSaliencySpectralResidual_create().computeSaliency(gray)
    if ok:
        sal = cv2.GaussianBlur(sal.astype(np.float32), (0, 0), 4)
        # only the spots that stand out most, as a light cost: busyness already covers the rest
        mask = np.maximum(mask, 0.25 * np.clip(2 * sal / max(float(sal.max()), 1e-6) - 1, 0, 1))
    return cv2.GaussianBlur(mask, (0, 0), 3)


CLOCK_EDGE = 96     # px the clock keeps from every screen edge (below the bar)
CLOCK_CORNER = 200  # and it is not this close to a side and the top/bottom at once
LAYOUT_CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "quickshell", "layout")
LAYOUT_CACHE_KEEP = 40  # entries (~3 MB each): the next random picks and recent wallpapers


def _cache_base(image_path, screen_width, screen_height):
    st = os.stat(image_path)
    key = f"{image_path}|{st.st_mtime_ns}|{st.st_size}|{screen_width}x{screen_height}"
    return os.path.join(LAYOUT_CACHE, hashlib.sha1(key.encode()).hexdigest()[:24])


def screen_image(image_path, screen_width, screen_height, warm=False):
    """The wallpaper as the screen shows it (cover-scaled, centre-cropped) and its subject_mask(): the slow
    part of a layout (~0.1 s each for a 4K file). From the cache when --warm prepared it; warm=True fills it."""
    base = _cache_base(image_path, screen_width, screen_height) if os.path.exists(image_path) else None
    if base and not warm and os.path.exists(base + ".npy"):
        color, subject = cv2.imread(base + ".png", cv2.IMREAD_COLOR), np.load(base + ".npy")
        if color is not None and color.shape[:2] == (screen_height, screen_width):
            return color, subject
    color = cv2.imread(image_path, cv2.IMREAD_COLOR)
    if color is None:
        raise FileNotFoundError(f"Image not found: {image_path}")
    oh, ow = color.shape[:2]
    scale = max(screen_width / ow, screen_height / oh)
    size = (int(ow * scale), int(oh * scale))
    color = center_crop(cv2.resize(color, size, interpolation=cv2.INTER_AREA), screen_width, screen_height)
    subject = subject_mask(color)
    if warm and base:
        os.makedirs(LAYOUT_CACHE, exist_ok=True)
        tmp = f"{base}.{os.getpid()}"
        cv2.imwrite(tmp + ".png", color)
        np.save(tmp + ".npy", subject)
        os.replace(tmp + ".png", base + ".png")
        os.replace(tmp + ".npy", base + ".npy")   # last: its presence means the entry is complete
        entries = sorted((e for e in os.scandir(LAYOUT_CACHE) if e.name.endswith(".npy")), key=lambda e: e.stat().st_mtime)
        for e in entries[:-LAYOUT_CACHE_KEEP]:
            for ext in (".npy", ".png"):
                try:
                    os.remove(e.path[:-4] + ext)
                except OSError:
                    pass
    return color, subject


def layout(image_path, screen_width, screen_height, widgets, avoid, gap=24, paddings=(200, 40, 0), stride=12,
           seed=None, tolerance=0.05, margin=48, reserved=None):
    """Places several widgets on one wallpaper without overlap, in least (or most) busy free spots.
    widgets: [{"w","h","busiest"}], with "sizes": [[w, h], ...] to also pick one of those looks, "x","y" to keep
    that spot (only its colour is measured), "alone" to give it a spot of its own (the clock), "optional" if it
    may be left out; avoid: [[x, y, w, h]] taken already (draggable widgets); reserved: {"top", "bottom", "left",
    "right"} strips along the screen edges kept clear (the bar), `margin` counting from them.
    Spots on the subject (people, see subject_mask()) cost extra, quiet or busy ones alike.
    The others are laid out together as one tidy group, the way the community presets
    (github.com/pctrade/end4-pCpresets) do it, instead of scattered over the screen (see compose()). A random one
    of the groups and spots about as quiet as the best one is taken, bigger looks more likely, so placing again
    gives another good arrangement. "alone" widgets (presets keep the clock apart, as the hero) and those no group
    fits get their own spot afterwards: a random one about as quiet as the best. An "optional" widget is left out
    when the group would not stay about as quiet with it.
    Returns, in input order, {"center_x", "center_y", "dominant_color"}, plus "look" (index into "sizes"), or
    {"drop": true} for an optional widget left out."""
    rng = random.Random(seed)
    color, subject = screen_image(image_path, screen_width, screen_height)
    subject = cv2.resize(subject, (color.shape[1], color.shape[0]))
    # the bar's strip is off limits: lay out in the rest of the screen as if it were all of it
    top, bottom, left, right = (max(0, int((reserved or {}).get(k, 0))) for k in ("top", "bottom", "left", "right"))
    color = color[top:color.shape[0] - bottom, left:color.shape[1] - right]
    subject = subject[top:subject.shape[0] - bottom, left:subject.shape[1] - right]
    arr = cv2.cvtColor(color, cv2.COLOR_BGR2GRAY).astype(np.float64)
    H, W = arr.shape
    ii = cv2.integral(arr, sdepth=cv2.CV_64F)
    ii2 = cv2.integral(arr ** 2, sdepth=cv2.CV_64F)
    si = cv2.integral(subject, sdepth=cv2.CV_64F)
    taken = [[int(x) - left, int(y) - top, int(w), int(h)] for x, y, w, h in avoid]
    # "about as quiet as the best": within this share of the whole picture's busyness
    slack = tolerance * max(float(arr.var()), 1.0)
    # covering the subject costs more than the busiest background: a widget over 10% of a face scores as if
    # it were on a stretch as busy as the whole picture
    subject_cost = 10 * max(float(arr.var()), 1.0)
    # a group covers more of the picture, so it gets more room: bigger looks and more layouts qualify
    group_slack = 2 * slack
    sizes = [[(max(1, min(int(sw), W)), max(1, min(int(sh), H))) for sw, sh in wd.get("sizes") or [(wd["w"], wd["h"])]]
             for wd in widgets]

    def mean(t, X, Y, w, h):
        return (t[Y + h, X + w] - t[Y, X + w] - t[Y + h, X] + t[Y, X]) / (w * h)

    def busyness(X, Y, w, h):
        return mean(ii2, X, Y, w, h) - mean(ii, X, Y, w, h) ** 2

    def on_subject(X, Y, w, h):
        return subject_cost * mean(si, X, Y, w, h)

    def free(X, Y, w, h):
        ok = np.ones(len(X), bool)
        for ax, ay, aw, ah in taken:
            ok &= (X + w + gap <= ax) | (ax + aw + gap <= X) | (Y + h + gap <= ay) | (ay + ah + gap <= Y)
        return ok

    def spots(w, h, busiest, pad, use_taken, corner=0):
        """Every free grid spot as (score, xs, ys) arrays; lower score = better. corner: not within this of
        a side and the top/bottom at once."""
        Y, X = (a.ravel() for a in np.meshgrid(np.arange(pad, H - h - pad + 1, stride),
                                                np.arange(pad, W - w - pad + 1, stride), indexing="ij"))
        var = busyness(X, Y, w, h)
        ok = free(X, Y, w, h) if use_taken else np.ones(len(X), bool)
        if corner:
            ok &= (np.minimum(X, W - w - X) >= corner) | (np.minimum(Y, H - h - Y) >= corner)
        return ((-var if busiest else var) + on_subject(X, Y, w, h))[ok], X[ok], Y[ok]

    def stack(dims, m, limit):
        """Offsets of rects `dims` stacked along axis m (1: down a column, 0: along a row) `gap` apart, another
        line beside the last when `limit` is reached; plus the group's size."""
        offs, pos, line, thick = [], 0, 0, 0
        for d in dims:
            if pos and pos + d[m] > limit:
                pos, line, thick = 0, line + thick + gap, 0
            o = [0, 0]
            o[m], o[1 - m] = pos, line
            offs.append(o)
            pos, thick = pos + d[m] + gap, max(thick, d[1 - m])
        return offs, [max(o[k] + d[k] for o, d in zip(offs, dims)) for k in (0, 1)]

    def compose(members):
        """The ways to lay `members` (widget indices) out as one group, as seen in the presets:
        - a column on the left/right edge or on a third line (Frosty, InkGirl, Rosepine, Lucy, Rails, Haimiya),
          more columns side by side when it's too tall (Vince, kurisu, Everforest),
        - two columns, one on each edge, balancing each other (Outline, Endfield, The_1975, Grass, Rosepine),
        - a row along the top/bottom edge or a third line (Leafs, Tokyo_Night, Mountain, Puppy_Duo, Catppuccin).
        A column takes each widget's widest look up to one width (a row: tallest up to one height), so the cards
        line up; wider (taller) ones first, aligned on the screen-edge side, `gap` apart, `margin` from the screen
        edges. Yields (rects [(dx, dy, w, h)] in `members` order, looks, xs, ys): the group's top-left spots,
        sliding along its line."""
        span = (W, H)
        for m in (1, 0):
            c = 1 - m
            for target in sorted({s[c] for i in members for s in sizes[i]}):
                fit = {i: [k for k, s in enumerate(sizes[i]) if s[c] <= target] for i in members}
                looks = {i: max(fit[i], key=lambda k: (sizes[i][k][c], sizes[i][k][0] * sizes[i][k][1])) if fit[i]
                         else min(range(len(sizes[i])), key=lambda k: sizes[i][k][c]) for i in members}
                order = sorted(members, key=lambda i: (-sizes[i][looks[i]][c], -sizes[i][looks[i]][m], rng.random()))
                dims = [sizes[i][looks[i]] for i in order]
                limit = span[m] - 2 * margin
                offs, g = stack(dims, m, limit)
                if max(d[m] for d in dims) > limit or g[c] > span[c] - 2 * margin:
                    continue
                along = np.arange(margin, span[m] - margin - g[m] + 1, stride)
                for at in (0, 1 / 3, 2 / 3, 1):
                    # the far side (right, bottom) aligns on its edge, extra lines growing inward
                    rects = {}
                    for i, o, d in zip(order, offs, dims):
                        r = list(o)
                        if at > 0.5:
                            r[c] = g[c] - o[c] - d[c]
                        rects[i] = (r[0], r[1], d[0], d[1])
                    cross = margin + at * (span[c] - 2 * margin - g[c]) if at in (0, 1) else span[c] * at - g[c] / 2
                    cross = np.full(len(along), int(max(margin, min(cross, span[c] - margin - g[c]))))
                    yield [rects[i] for i in members], looks, *((cross, along) if m == 1 else (along, cross))
                # lone or small cards on each side look scattered: two a side at least, of cards two grid units
                # wide (276) or more, alternating so both sides are alike
                if m == 1 and len(members) >= 4 and target >= 276:
                    cols, heights = ([], []), [0, 0]
                    for n, (i, d) in enumerate(zip(order, dims)):
                        cols[n % 2].append((i, d))
                        heights[n % 2] += d[1] + gap
                    gw = W - 2 * margin
                    if max(heights) - gap > limit or sum(max(d[0] for _, d in col) for col in cols) + gap > gw:
                        continue
                    gh = max(heights) - gap
                    rects = {}
                    for k, col in enumerate(cols):
                        y = (gh - (heights[k] - gap)) // 2
                        for i, d in col:
                            rects[i] = (gw - d[0] if k else 0, y, d[0], d[1])
                            y += d[1] + gap
                    along = np.arange(margin, H - margin - gh + 1, stride)
                    yield [rects[i] for i in members], looks, np.full(len(along), margin), along

    def candidates(members, busiest):
        """compose(members) with each group's free spots scored by its worst card, so none sits on the subject
        (or, busiest, off it): (best, area, rects, looks, scores, xs, ys)."""
        out = []
        for rects, looks, X, Y in compose(members):
            area = sum(w * h for _, _, w, h in rects)
            var = np.array([busyness(X + dx, Y + dy, w, h) for dx, dy, w, h in rects])
            ok = np.logical_and.reduce([free(X + dx, Y + dy, w, h) for dx, dy, w, h in rects])
            if ok.any():
                cover = np.max([on_subject(X + dx, Y + dy, w, h) for dx, dy, w, h in rects], axis=0)
                score = ((-var.min(axis=0) if busiest else var.max(axis=0)) + cover)[ok]
                out.append((score.min(), area, rects, looks, score, X[ok], Y[ok]))
        return out

    out = [None] * len(widgets)

    def put(i, x, y, look=0):
        w, h = sizes[i][look]
        taken.append([x, y, w, h])
        b, g, r = (int(v) for v in color[y:y + h, x:x + w].reshape(-1, 3).mean(axis=0))
        out[i] = {"center_x": left + x + w // 2, "center_y": top + y + h // 2, "dominant_color": f"#{r:02x}{g:02x}{b:02x}"}
        if "sizes" in widgets[i]:
            out[i]["look"] = look

    # kept spots first, so the others are placed around them
    for i, wd in enumerate(widgets):
        if "x" in wd:
            w, h = sizes[i][0]
            put(i, max(0, min(int(wd["x"]) - left, W - w)), max(0, min(int(wd["y"]) - top, H - h)))
    for busiest in (False, True):
        members = [i for i, wd in enumerate(widgets) if "x" not in wd and not wd.get("alone") and bool(wd.get("busiest")) == busiest]
        optional = [i for i in members if widgets[i].get("optional")]
        rng.shuffle(optional)
        members = [i for i in members if i not in optional] + optional
        n = max(1, len(members) - len(optional))
        if not members or not (cands := candidates(members[:n], busiest)):
            continue
        # as many of the optional ones as keep the group about as quiet as without them
        base = min(c[0] for c in cands)
        for more in range(len(members), n, -1):
            if (c := candidates(members[:more], busiest)) and min(x[0] for x in c) <= base + group_slack:
                n, cands = more, c
                break
        for i in members[n:]:
            out[i] = {"drop": True}
        best = min(c[0] for c in cands)
        good = [c for c in cands if c[0] <= best + group_slack]
        # bigger looks more likely: a size first (by area squared), then any good layout of that size
        areas = sorted({c[1] for c in good})
        area = rng.choices(areas, weights=[a ** 2 for a in areas])[0]
        _, _, rects, looks, score, xs, ys = rng.choice([c for c in good if c[1] == area])
        j = rng.choice(np.flatnonzero(score <= best + group_slack))
        for i, (dx, dy, _, _) in zip(members[:n], rects):
            put(i, int(xs[j]) + dx, int(ys[j]) + dy, looks[i])
    # the rest on their own, biggest first
    for i in sorted((i for i in range(len(widgets)) if out[i] is None), key=lambda i: -widgets[i]["w"] * widgets[i]["h"]):
        # roomy margins first; tighter ones if that is where the quiet is or the screen is getting full;
        # overlap only as a last resort
        # the clock ("alone") never hugs an edge or sits in a corner, unless nothing else fits
        tries = ([(paddings[0], True, CLOCK_CORNER), (CLOCK_EDGE, True, CLOCK_CORNER), (CLOCK_EDGE, False, CLOCK_CORNER)]
                 if widgets[i].get("alone") else [(pad, True, 0) for pad in paddings]) + [(0, False, 0)]
        levels = [[f for f in ((k, *spots(w, h, bool(widgets[i].get("busiest")), pad, use_taken, corner))
                               for k, (w, h) in enumerate(sizes[i])) if len(f[1])]
                  for pad, use_taken, corner in tries]
        best = min(f[1].min() for found in levels[:-1] for f in found) if any(levels[:-1]) else None
        found = next(found for found in levels if found and (best is None or min(f[1].min() for f in found) <= best + slack))
        best = min(f[1].min() for f in found)
        look, score, xs, ys = rng.choice([f for f in found if f[1].min() <= best + slack])
        j = rng.choice(np.flatnonzero(score <= best + slack))
        put(i, int(xs[j]), int(ys[j]), look)
    return out


def _layout_self_test():
    import tempfile
    def apart(a, b):
        return a[0] + a[2] <= b[0] or b[0] + b[2] <= a[0] or a[1] + a[3] <= b[1] or b[1] + b[3] <= a[1]
    img = np.full((1080, 1920, 3), 128, np.uint8)
    img[:, :960] = np.random.default_rng(0).integers(0, 255, (1080, 960, 3), dtype=np.uint8)  # busy left half
    path = os.path.join(tempfile.mkdtemp(), "t.png")
    cv2.imwrite(path, img)
    for seed in range(5):
        res = layout(path, 1920, 1080, [{"w": 300, "h": 300}, {"w": 300, "h": 200}, {"w": 400, "h": 150, "busiest": True}], [[1500, 300, 100, 100]], seed=seed)
        rects = [(r["center_x"] - w // 2, r["center_y"] - h // 2, w, h) for r, (w, h) in zip(res, [(300, 300), (300, 200), (400, 150)])]
        for i, a in enumerate(rects):
            for b in rects[i + 1:] + [(1500, 300, 100, 100)]:
                assert apart(a, b), (a, b)
        assert rects[0][0] >= 936 and rects[1][0] >= 936, rects   # quiet widgets on the plain half
        assert rects[2][0] + rects[2][2] <= 960, rects            # busiest one on the noisy half
    # placing again gives other spots, still on the plain half (a sliver over the edge is about as quiet)
    spots = {(r["center_x"], r["center_y"]) for seed in range(10) for r in layout(path, 1920, 1080, [{"w": 300, "h": 300}], [], seed=seed)}
    assert len(spots) >= 5 and all(cx - 150 >= 936 for cx, _ in spots), spots
    kept = layout(path, 1920, 1080, [{"w": 300, "h": 300}, {"w": 200, "h": 200, "x": 1600, "y": 50}], [])
    assert (kept[1]["center_x"], kept[1]["center_y"]) == (1700, 150), kept   # a kept spot stays put
    assert apart((kept[0]["center_x"] - 150, kept[0]["center_y"] - 150, 300, 300), (1600, 50, 200, 200)), kept
    # a look is picked among those that fit the quiet part: a 600x600 calm square in a busy picture
    img = np.random.default_rng(1).integers(0, 255, (1080, 1920, 3), dtype=np.uint8)
    img[240:840, 1100:1700] = 128
    cv2.imwrite(path, img)
    sizes = [[200, 200], [300, 300], [800, 800]]
    looks = []
    for seed in range(10):
        r = layout(path, 1920, 1080, [{"w": 300, "h": 300, "sizes": sizes}], [], seed=seed)[0]
        w, h = sizes[r["look"]]
        x, y = r["center_x"] - w // 2, r["center_y"] - h // 2
        assert 1090 <= x and x + w <= 1710 and 230 <= y and y + h <= 850, (r, x, y)
        looks.append(r["look"])
    # never the one that doesn't fit; the bigger of the others mostly, the small one sometimes
    assert 2 not in looks and looks.count(1) > looks.count(0) > 0, looks
    # several widgets make one tidy group on the plain half: aligned, `gap` apart, away from the edges, mostly big
    img = np.full((1080, 1920, 3), 128, np.uint8)
    img[:, :960] = np.random.default_rng(0).integers(0, 255, (1080, 960, 3), dtype=np.uint8)
    cv2.imwrite(path, img)
    cards = [[132, 120], [276, 120], [420, 120], [276, 252], [420, 252]]
    widgets = [{"w": 132, "h": 120, "sizes": cards} for _ in range(3)] + [
        {"w": 420, "h": 120, "sizes": [[420, 120], [132, 384]]}, {"w": 240, "h": 240, "alone": True}]
    arrangements, share = set(), []
    for seed in range(10):
        res = layout(path, 1920, 1080, widgets, [], seed=seed)
        rects = [(r["center_x"] - w // 2, r["center_y"] - h // 2, w, h)
                 for r, (w, h) in zip(res, [wd["sizes"][r.get("look", 0)] if "sizes" in wd else (wd["w"], wd["h"]) for wd, r in zip(widgets, res)])]
        arrangements.add(tuple(rects))
        for i, a in enumerate(rects):
            assert a[0] >= 936, rects
            for b in rects[i + 1:]:
                assert apart(a, b), (a, b)
        group = rects[:4]
        for i, (x, y, w, h) in enumerate(group):
            assert x >= 48 and y >= 48 and x + w <= 1872 and y + h <= 1032, group
            others = group[:i] + group[i + 1:]
            assert any(x == o[0] or x + w == o[0] + o[2] or y == o[1] or y + h == o[1] + o[3] for o in others), group
            assert any(o[1] - y - h == 24 or y - o[1] - o[3] == 24 or o[0] - x - w == 24 or x - o[0] - o[2] == 24 for o in others), group
        share.append(sum(w * h for *_, w, h in group[:3]) / (3 * 420 * 252))
    assert len(arrangements) >= 3, arrangements
    assert sum(share) / len(share) >= 0.5, share   # not mostly the smallest looks
    # the bar's strip stays clear, `margin` below it for the group
    for seed in range(5):
        res = layout(path, 1920, 1080, widgets, [], seed=seed, reserved={"top": 45})
        for r, wd in zip(res, widgets):
            h = wd["sizes"][r.get("look", 0)][1] if "sizes" in wd else wd["h"]
            assert r["center_y"] - h // 2 >= (45 + CLOCK_EDGE if wd.get("alone") else 45 + 48), res
    # the clock stays off the edges and out of the corners, even when the only quiet patch is a corner
    corner_img = np.random.default_rng(1).integers(0, 255, (1080, 1920, 3), dtype=np.uint8)
    corner_img[:320, :320] = 128
    corner_path = os.path.join(tempfile.mkdtemp(), "c.png")
    cv2.imwrite(corner_path, corner_img)
    for seed in range(5):
        r = layout(corner_path, 1920, 1080, [{"w": 240, "h": 240, "alone": True}], [], seed=seed)[0]
        x, y = r["center_x"] - 120, r["center_y"] - 120
        assert min(x, y, 1920 - 240 - x, 1080 - 240 - y) >= CLOCK_EDGE, r
        assert min(x, 1920 - 240 - x) >= CLOCK_CORNER or min(y, 1080 - 240 - y) >= CLOCK_CORNER, r
    # the subject is avoided even when it is calmer than the rest: here a "person" on the plain half
    global subject_mask
    real = subject_mask
    subject_mask = lambda color: np.pad(np.ones((180, 160), np.float32), ((0, 0), (160, 0)))
    try:
        for seed in range(5):
            for r in layout(path, 1920, 1080, [{"w": 300, "h": 300}, {"w": 300, "h": 200}], [], seed=seed):
                assert r["center_x"] + 150 <= 1000, r
    finally:
        subject_mask = real
    # optional widgets are left out when they'd go on the busy part: a calm pocket for two cards on the right
    img = np.random.default_rng(2).integers(0, 255, (1080, 1920, 3), dtype=np.uint8)
    img[300:860, 1430:1890] = 128
    cv2.imwrite(path, img)
    widgets = [{"w": 420, "h": 252}] + [{"w": 420, "h": 252, "optional": True} for _ in range(3)]
    for seed in range(5):
        res = layout(path, 1920, 1080, widgets, [], seed=seed)
        kept = [r for r in res if not r.get("drop")]
        assert not res[0].get("drop") and len(kept) == 2, res
        for r in kept:
            assert 1406 <= r["center_x"] - 210 and r["center_x"] + 210 <= 1914 and 276 <= r["center_y"] - 126 and r["center_y"] + 126 <= 884, res
    # a warmed cache gives the same layout as reading the image
    global LAYOUT_CACHE
    real_cache, LAYOUT_CACHE = LAYOUT_CACHE, tempfile.mkdtemp()
    try:
        ws = [{"w": 300, "h": 300}, {"w": 300, "h": 200}, {"w": 350, "h": 350, "alone": True}]
        cold = layout(path, 1920, 1080, ws, [], seed=3)
        screen_image(path, 1920, 1080, warm=True)
        assert len(os.listdir(LAYOUT_CACHE)) == 2
        assert layout(path, 1920, 1080, ws, [], seed=3) == cold
    finally:
        LAYOUT_CACHE = real_cache
    print("layout self-test ok")


if __name__ == "__main__":
    import sys
    if len(sys.argv) > 1 and sys.argv[1] == "--self-test-layout":
        _layout_self_test()
    elif len(sys.argv) > 1 and sys.argv[1] == "--warm":
        # --warm <image> <screen_w> <screen_h>: prepare screen_image() for a later --layout
        screen_image(sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), warm=True)
    elif len(sys.argv) > 1 and sys.argv[1] == "--layout":
        # --layout <image> <screen_w> <screen_h> <json {"widgets": [...], "avoid": [...], "reserved": {"top": px, ...}}>
        req = json.loads(sys.argv[5])
        print(json.dumps(layout(sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), req["widgets"], req.get("avoid", []),
                                reserved=req.get("reserved"))))
    else:
        main()
