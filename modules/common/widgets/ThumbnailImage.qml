import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * Thumbnail image. It currently generates to the right place at the right size, but does not handle metadata/maintenance on modification.
 * See Freedesktop's spec: https://specifications.freedesktop.org/thumbnail-spec/thumbnail-spec-latest.html
 */
StyledImage {
    id: root

    property bool generateThumbnail: true
    required property string sourcePath
    property string thumbnailSizeName: Images.thumbnailSizeNameForDimensions(sourceSize.width, sourceSize.height)
    property string thumbnailPath: thumbnailPathForSize(thumbnailSizeName)
    function thumbnailPathForSize(sizeName) {
        if (sourcePath.length == 0) return "";
        const resolvedUrlWithoutFileProtocol = FileUtils.trimFileProtocol(`${Qt.resolvedUrl(sourcePath)}`);
        // Escaped like GLib's g_filename_to_uri (and Dolphin/KIO), which keep $&+,:=@ as is,
        // so thumbnails other apps already made are found
        const encodedUrlWithoutFileProtocol = resolvedUrlWithoutFileProtocol.split("/")
            .map(part => encodeURIComponent(part).replace(/%(24|26|2B|2C|3A|3D|40)/g, decodeURIComponent)).join("/");
        const md5Hash = Qt.md5(`file://${encodedUrlWithoutFileProtocol}`);
        return `${Directories.genericCache}/thumbnails/${sizeName}/${md5Hash}.png`;
    }
    // Shown while the wanted size is generated: the nearest size already cached, larger first
    readonly property list<string> fallbackPaths: {
        const names = Object.keys(Images.thumbnailSizes);
        const wanted = names.indexOf(thumbnailSizeName);
        return [...names.slice(wanted + 1), ...names.slice(0, wanted).reverse()].map(name => thumbnailPathForSize(name));
    }
    source: thumbnailPath

    asynchronous: true
    smooth: true
    mipmap: false

    opacity: status === Image.Ready ? 1 : 0
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    // Also on creation: if the size is already final then, onSourceSizeChanged never fires
    Component.onCompleted: if (root.generateThumbnail) thumbnailGeneration.running = true
    onSourceSizeChanged: {
        if (!root.generateThumbnail) return;
        thumbnailGeneration.running = false;
        thumbnailGeneration.running = true;
    }
    Process {
        id: thumbnailGeneration
        command: {
            const maxSize = Images.thumbnailSizes[root.thumbnailSizeName];
            const thumbPath = FileUtils.trimFileProtocol(root.thumbnailPath);
            // Paths are passed as positional args ($1..$3), never interpolated into the
            // script, so quotes in file names can neither break nor inject into it.
            // Exit codes: 0 = already cached, 1 = generated, 2 = failed.
            // Prints a cached thumbnail of another size ($4...) to show meanwhile.
            return ["bash", "-c", `
                thumb="$1"; src="$2"; max="$3"; shift 3
                [ -f "$thumb" ] && exit 0
                for f in "$@"; do [ -f "$f" ] && { echo "$f"; break; }; done
                mkdir -p "$(dirname "$thumb")"
                tmp="$thumb.$$.tmp.png"
                trap 'kill "$pid" 2>/dev/null; rm -f "$tmp"' EXIT
                case "\${src,,}" in
                    # magick decodes every frame of a video (hangs): one representative frame via ffmpeg
                    *.mp4|*.webm|*.mkv|*.mov|*.avi|*.gif)
                        ffmpeg -nostdin -v error -y -i "$src" -frames:v 1 -vf "thumbnail=50,scale=$max:$max:force_original_aspect_ratio=decrease" "$tmp" & pid=$! ;;
                    # many cards generate at once: one thread each, and let libjpeg decode 4K photos at a reduced size
                    *) MAGICK_THREAD_LIMIT=1 magick -define jpeg:size="$max"x"$max" "$src" -resize "$max"x"$max" "$tmp" & pid=$! ;;
                esac
                wait "$pid" && mv "$tmp" "$thumb" && exit 1
                exit 2
            `, "_", thumbPath, root.sourcePath, `${maxSize}`, ...root.fallbackPaths.map(path => FileUtils.trimFileProtocol(path))]
        }
        stdout: SplitParser {
            onRead: data => root.source = `file://${data}`
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 1) root.reload();
        }
    }

    // Shows the wanted thumbnail again (also after a fallback), e.g. once it has been generated
    function reload() {
        if (root.source.toString() === root.thumbnailPath) root.source = "";
        root.source = Qt.binding(() => root.thumbnailPath);
    }
}
