pragma Singleton
pragma ComponentBehavior: Bound

// From https://git.outfoxxed.me/outfoxxed/nixnew
// It does not have a license, but the author is okay with redistribution.

import QtQml.Models
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.modules.common

/**
 * A service that provides easy access to the active Mpris player.
 */
Singleton {
	id: root;
	property list<MprisPlayer> players: Mpris.players.values.filter(player => isRealPlayer(player));
	property MprisPlayer trackedPlayer: null;

	readonly property string preferredPlayerName: Config.options.bar.media.preferredPlayer.trim().toLowerCase();
	readonly property MprisPlayer preferredPlayer: {
		if (preferredPlayerName.length === 0) return null;
		const _ = root.players.length;
		for (const p of root.players) {
			if ((p.identity ?? "").toLowerCase().includes(preferredPlayerName) ||
				(p.desktopEntry ?? "").toLowerCase().includes(preferredPlayerName))
				return p;
		}
		return null;
	}

	property MprisPlayer activePlayer: preferredPlayer ?? trackedPlayer;
	signal trackChanged(reverse: bool);

	property bool __reverse: false;

	property var activeTrack;

	readonly property bool hasActivePlasmaIntegration: Mpris.players.values.some(
		p => p.dbusName?.startsWith('org.mpris.MediaPlayer2.plasma-browser-integration')
	)
	function isRealPlayer(player) {
        if (!Config.options.media.filterDuplicatePlayers) {
            return true;
        }
        return (
            // Remove native browser buses only if plasma-browser-integration is actually active on D-Bus
            !(hasActivePlasmaIntegration && player.dbusName.startsWith('org.mpris.MediaPlayer2.firefox')) && !(hasActivePlasmaIntegration && player.dbusName.startsWith('org.mpris.MediaPlayer2.chromium')) &&
            // playerctld just copies other buses and we don't need duplicates
            !player.dbusName?.startsWith('org.mpris.MediaPlayer2.playerctld') &&
            // Non-instance mpd bus
            !(player.dbusName?.endsWith('.mpd') && !player.dbusName.endsWith('MediaPlayer2.mpd')));
    }

	// Which player to show and control. Playing beats paused, and among the playing ones the one that started
	// last wins. With nothing playing, the app you used last (kept across shell restarts): an app counts as
	// used once it has played for 3 s, or when you play/pause/skip it through the shell, so a moment of
	// background autoplay (e.g. a muted reel in the Instagram panel) doesn't take over.
	property var playingSince: ({}) // D-Bus name -> when it started playing (this session)
	function appKey(player): string { return player?.identity || player?.dbusName || ""; }
	function lastUsed(player): real { return Persistent.states.media.lastUsed[root.appKey(player)] ?? 0; }
	function markUsed(player): void {
		const key = root.appKey(player);
		if (!key) return;
		const next = Object.assign({}, Persistent.states.media.lastUsed);
		next[key] = Date.now();
		Persistent.states.media.lastUsed = next;
	}

	Instantiator {
		model: Mpris.players;

		Connections {
			required property MprisPlayer modelData;
			target: modelData;

			Component.onCompleted: onIsPlayingChanged()

			function onIsPlayingChanged() {
				if (modelData.isPlaying) root.playingSince[modelData.dbusName] = Date.now();
				else delete root.playingSince[modelData.dbusName];
				root.retrack();
			}
		}
	}

	// a player that has kept playing for 3 s counts as used
	Timer {
		interval: 1000
		repeat: true
		running: root.players.some(p => p.isPlaying)
		onTriggered: {
			for (const p of root.players) {
				const since = root.playingSince[p.dbusName];
				if (p.isPlaying && since && Date.now() - since >= 3000 && root.lastUsed(p) < since)
					root.markUsed(p);
			}
		}
	}

	onPlayersChanged: retrack();
	// the saved history loads after startup's first pick
	Connections {
		target: Persistent.states.media
		function onLastUsedChanged() { root.retrack(); }
	}

	// The YouTube wallpaper (kpopping) only counts when there's nothing else.
	function retrack(): void {
		const all = Array.from(root.players);
		const others = all.filter(p => p.dbusName !== "org.mpris.MediaPlayer2.kpopping");
		const pool = others.length > 0 ? others : all;
		const best = (list, score) => list.reduce((a, b) => score(b) > score(a) ? b : a, list[0] ?? null);
		const playing = pool.filter(p => p.isPlaying);
		root.trackedPlayer = playing.length > 0 ? best(playing, p => root.playingSince[p.dbusName] ?? 0) : best(pool, p => root.lastUsed(p));
	}

	Connections {
		target: activePlayer

		function onPostTrackChanged() {
			root.updateTrack();
		}

		function onTrackArtUrlChanged() {
			if (root.activePlayer?.uniqueId == root.activeTrack?.uniqueId && root.activePlayer?.trackArtUrl != root.activeTrack?.artUrl) {
				// cantata likes to send cover updates *BEFORE* updating the track info.
				// as such, art url changes shouldn't be able to break the reverse animation
				const r = root.__reverse;
				root.updateTrack();
				root.__reverse = r;
			}
		}
	}

	onActivePlayerChanged: this.updateTrack();

	function updateTrack() {
		//console.log(`update: ${this.activePlayer?.trackTitle ?? ""} : ${this.activePlayer?.trackArtists}`)
		this.activeTrack = {
			uniqueId: this.activePlayer?.uniqueId ?? 0,
			artUrl: this.activePlayer?.trackArtUrl ?? "",
			title: this.activePlayer?.trackTitle || Translation.tr("Unknown Title"),
			artist: this.activePlayer?.trackArtist || Translation.tr("Unknown Artist"),
			album: this.activePlayer?.trackAlbum || Translation.tr("Unknown Album"),
		};

		this.trackChanged(__reverse);
		this.__reverse = false;
	}

	property bool isPlaying: this.activePlayer && this.activePlayer.isPlaying;
	property bool canTogglePlaying: this.activePlayer?.canTogglePlaying ?? false;
	function togglePlaying() {
		if (!this.canTogglePlaying) return;
		root.markUsed(this.activePlayer);
		this.activePlayer.togglePlaying();
	}

	property bool canGoPrevious: this.activePlayer?.canGoPrevious ?? false;
	function previous() {
		if (this.canGoPrevious) {
			root.markUsed(this.activePlayer);
			this.__reverse = true;
			this.activePlayer.previous();
		}
	}

	property bool canGoNext: this.activePlayer?.canGoNext ?? false;
	function next() {
		if (this.canGoNext) {
			root.markUsed(this.activePlayer);
			this.__reverse = false;
			this.activePlayer.next();
		}
	}

	property bool canChangeVolume: this.activePlayer && this.activePlayer.volumeSupported && this.activePlayer.canControl;

	property bool loopSupported: this.activePlayer && this.activePlayer.loopSupported && this.activePlayer.canControl;
	property var loopState: this.activePlayer?.loopState ?? MprisLoopState.None;
	function setLoopState(loopState: var) {
		if (this.loopSupported) {
			this.activePlayer.loopState = loopState;
		}
	}

	property bool shuffleSupported: this.activePlayer && this.activePlayer.shuffleSupported && this.activePlayer.canControl;
	property bool hasShuffle: this.activePlayer?.shuffle ?? false;
	function setShuffle(shuffle: bool) {
		if (this.shuffleSupported) {
			this.activePlayer.shuffle = shuffle;
		}
	}

	function setActivePlayer(player: MprisPlayer) {
		const targetPlayer = player ?? root.players[0] ?? null;
		console.log(`[Mpris] Active player ${targetPlayer} << ${activePlayer}`)

		if (targetPlayer && this.activePlayer) {
			this.__reverse = Mpris.players.indexOf(targetPlayer) < Mpris.players.indexOf(this.activePlayer);
		} else {
			// always animate forward if going to null
			this.__reverse = false;
		}

		if (targetPlayer) root.markUsed(targetPlayer); // picking one in a player list counts as using it
		this.trackedPlayer = targetPlayer;
	}

	IpcHandler {
		target: "mpris"

		function pauseAll(): void {
			for (const player of Mpris.players.values) {
				if (player.canPause) player.pause();
			}
		}

		function playPause(): void { root.togglePlaying(); }
		function previous(): void { root.previous(); }
		// Like upstream's media-key command: skip to the end when the player has no next (browser videos)
		function next(): void {
			if (root.canGoNext) root.next();
			else if (root.activePlayer?.canSeek) root.activePlayer.position = root.activePlayer.length;
		}
	}
}