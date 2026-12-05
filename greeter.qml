//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_LOGGING_RULES=qt.text.font.db.info=false
// greetd login screen (started by greeter/start.sh). It is the lock screen itself:
// LockSurface, the clock widget and the lock blur settings, read from the user's own
// config, so any lock-screen change shows up here too. Only the password goes to greetd.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Greetd
import qs
import qs.services
import qs.modules.common
import qs.modules.common.panels.lock
import "greeter"

ShellRoot {
    id: root
    readonly property string user: Quickshell.env("END4_GREETER_USER") || Quickshell.env("USER")

    Component.onCompleted: {
        GlobalStates.screenLocked = true; // lock-only looks: locked clock style, centred clock, "Locked" text
        SystemInfo.username = root.user;
    }
    Connections {
        target: SystemInfo
        // SystemInfo runs whoami, which says "greeter" here
        function onUsernameChanged() { SystemInfo.username = root.user; }
    }

    LockContext {
        id: ctx
        function fail() {
            if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
            clearText();
            unlockInProgress = false;
            showFailure = true;
            GlobalStates.screenUnlockFailed = true;
        }
        // Same field and buttons as the lock screen; the password goes to greetd instead of PAM.
        function tryUnlock(alsoInhibitIdle = false) {
            unlockInProgress = true;
            if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
            Greetd.createSession(root.user);
        }
        onUnlocked: action => {
            if (action === LockContext.ActionEnum.Unlock) {
                // the Exec of /usr/share/wayland-sessions/hyprland.desktop; its startup chatter
                // would print on the console between greeter and desktop, so it goes to a file
                Greetd.launch(["sh", "-c", 'exec start-hyprland >"${XDG_RUNTIME_DIR:-/tmp}/start-hyprland.log" 2>&1'], ["XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=Hyprland", "XDG_SESSION_DESKTOP=Hyprland"]);
                return;
            }
            if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
            Quickshell.execDetached(["systemctl", action === LockContext.ActionEnum.Poweroff ? "poweroff" : "reboot"]);
        }
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired) Greetd.respond(ctx.currentText);
        }
        function onAuthFailure(message) { ctx.fail(); }
        function onError(error) {
            console.warn("[greeter] greetd error:", error);
            ctx.fail();
        }
        function onReadyToLaunch() { ctx.unlocked(ctx.targetAction); }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            WlrLayershell.namespace: "quickshell:greeter"
            color: "black"
            GreeterScreen { anchors.fill: parent; context: ctx }
        }
    }
}
