/**
 * Replaces `global.WebSocket` with a fake for the AI panel integration specs, so
 * that a connection attempt reaches the fake instead of a real socket. Only the
 * transport is faked; MSW handles HTTP here, not the websocket.
 *
 * Install it from `beforeEach` and restore it from `afterEach`, as
 * `setupDuoChatTest` and `teardownDuoChatTest` do.
 */
const READY_STATE = { CONNECTING: 0, OPEN: 1, CLOSING: 2, CLOSED: 3 };

const state = {
  sockets: [],
  originalWebSocket: null,
  isInstalled: false,
};

/**
 * Stands in for a browser `WebSocket`. Client-facing methods (`send`, `close`)
 * record what the client did; `simulateOpen` plays the part of the server.
 */
class FakeWebSocket {
  constructor(url) {
    this.url = url;
    this.readyState = READY_STATE.CONNECTING;
    this.sent = [];
    this.closeCalls = [];
    this.onopen = null;
    this.onmessage = null;
    this.onclose = null;
    this.onerror = null;

    state.sockets.push(this);

    // A real socket opens on its own; do the same so specs don't have to drive a
    // handshake they aren't testing.
    setTimeout(() => this.simulateOpen(), 0);
  }

  send(payload) {
    // A real socket throws `InvalidStateError` once it is no longer OPEN.
    // `stream_worker.send()` guards on `readyState === OPEN`, so this only fires
    // if that guard is ever lost -- which is exactly when we want to hear about it.
    if (this.readyState !== READY_STATE.OPEN) {
      throw new Error(
        `Tried to send on a socket in readyState ${this.readyState}; a real WebSocket would throw.`,
      );
    }

    this.sent.push(payload);
  }

  close(code, reason) {
    this.closeCalls.push({ code, reason });
    // A real socket sits in CLOSING until the close event lands, and only then
    // becomes CLOSED.
    this.readyState = READY_STATE.CLOSING;

    // A real socket emits `close` even when the client initiated it, so emit it
    // here too and let the production code decide what to do with it. On this
    // path `stream_worker.disconnect()` nulls its `socket` reference before the
    // event arrives, and its handler is guarded by `socket === ws`, so a
    // client-initiated close is deliberately *not* reported to the workflow stream.
    // Emitting it anyway keeps that guard under test instead of hiding it.
    //
    // Deferred to a later task because `stream_worker.connect()` disconnects and
    // then immediately reopens; firing synchronously would order the close
    // before the reconnect, which a real socket never does.
    setTimeout(() => {
      this.readyState = READY_STATE.CLOSED;
      this.onclose?.({ code, reason: reason ?? '' });
    }, 0);
  }

  simulateOpen() {
    if (this.readyState !== READY_STATE.CONNECTING) {
      return;
    }
    this.readyState = READY_STATE.OPEN;
    this.onopen?.({});
  }
}

// `stream_worker` reads these off the global constructor, so the fake carries
// them. Assigned once, rather than on every install.
Object.assign(FakeWebSocket, READY_STATE);

/**
 * Call from `beforeEach`. Pair with `restoreWebSocket()`.
 *
 * Safe to call twice without an intervening restore: the real constructor is
 * captured only on the first install. Capturing it again would record
 * `FakeWebSocket` as the "original", and `restoreWebSocket()` would then leave the
 * fake installed for the rest of the process -- every later spec in the same file
 * would silently keep using it.
 */
export const installWebSocketMock = () => {
  state.sockets = [];

  if (!state.isInstalled) {
    state.originalWebSocket = global.WebSocket;
    state.isInstalled = true;
  }

  global.WebSocket = FakeWebSocket;
};

/**
 * Call from `afterEach`.
 *
 * A no-op unless a mock is currently installed, so calling it twice -- or without
 * a matching install -- cannot overwrite the real constructor with `null`.
 */
export const restoreWebSocket = () => {
  if (!state.isInstalled) {
    return;
  }

  global.WebSocket = state.originalWebSocket;
  state.originalWebSocket = null;
  state.isInstalled = false;
  state.sockets = [];
};
