#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""A headless Feijian peer for machines Flutter cannot run on.

Why this exists: the app is Flutter, and Flutter's macOS toolchain needs a much
newer macOS than 10.9.5 (Mavericks) — the oldest Mac still in a drawer can't
build it, can't run `flutter pub get`, and can't run the built app either. But
10.9.5 ships Python 2.7.5, and the Feijian wire protocol is plain JSON over UDP
and TCP. So this script implements enough of that protocol for the old machine
to be a real device on the LAN: it is discovered, it sends and receives text,
and it sends and receives single files.

It is not the app. No window, no history, no folders, no images. What it is is
a second endpoint for testing and for moving a file to or from a machine that
has no other way in.

It is written for **Python 2.7.5** (what 10.9.5 has, no install needed) and it
also runs unchanged on Python 3 — `tool/lan_peer.dart` is tested against it that
way on Windows.

    python mac_peer.py                     # name defaults to the host name
    python mac_peer.py --name Old-Mac --inbox ~/Downloads/Feijian

Commands, typed at the prompt:

    list                 devices heard from, numbered
    send <who> <text>    send a message; <who> is a number, id prefix, or name
    file <who> <path>    send one file
    connect <who>        dial now instead of waiting for the next announce
    help
    quit

Options:

    --name <name>        device name shown to others
    --port <port>        our TCP port (default 24250)
    --discovery-port     UDP port to listen and announce on (default 24250)
    --id <uuid>          stable device id, so the app recognises us across runs
    --inbox <dir>        where received files land (default ./feijian-inbox)
    --decline            refuse every offer instead of accepting it
    --verbose            log every frame

The protocol it implements is design.md §4.1 (discovery), §4.2 (framing),
§4.4 (connections), §4.5 (messages) and §4.6 (one file at a time). Field names
are not invented here: every key below was read off `lib/core/` and matched
against the app's own encoder.

**What it deliberately does not do** — each one would need code the old Mac
cannot run anyway, or is out of scope for a companion peer:

  * folders (it answers `unsupported`, which is a sentence the app already has)
  * resume (`resumeFrom` is always 0, so are the app's — §4.6.1)
  * the offline queue, the database, history, settings
  * the image viewer, the tray, the sound

Security: the protocol is plaintext by design (§9.1). Treat this like the app:
trusted LAN only.
"""

from __future__ import print_function

import argparse
import json
import os
import socket
import struct
import sys
import threading
import time
import uuid

try:
    unicode
except NameError:                                          # Python 3
    unicode = str

# Python 2's ``str`` is bytes, and JSON hands back ``unicode``; Python 3 has one
# string type. Every check for "is this a string" has to see both.
string_types = (str, unicode)

try:
    input = raw_input                                     # Python 2
except NameError:
    pass

# --- The wire, as lib/core/constants.dart states it -------------------------

PROTOCOL_VERSION = 1
DEFAULT_PORT = 24250                                       # kDiscoveryPort
MULTICAST_GROUP = '239.255.42.50'                          # kMulticastGroup
BROADCAST_ADDRESS = '255.255.255.255'                      # kBroadcastAddress

CHUNK_SIZE = 256 * 1024                                    # kChunkSize
MAX_FRAME_HEADER = 1024 * 1024                             # kMaxFrameHeader
MAX_NAME_LENGTH = 64                                       # kMaxDeviceNameLength

ANNOUNCE_INTERVAL = 5.0                                    # kAnnounceInterval
PEER_OFFLINE_AFTER = 15.0                                  # kPeerOfflineAfter
PEER_REMOVE_AFTER = 60.0                                   # kPeerRemoveAfter
HEARTBEAT_INTERVAL = 30.0                                  # kHeartbeatInterval
OFFER_TIMEOUT = 60.0                                       # kOfferTimeout
RECEIPT_TIMEOUT = 30.0                                     # kTransferReceiptTimeout
CONNECT_TIMEOUT = 8.0                                      # kConnectTimeout
HANDSHAKE_TIMEOUT = 10.0                                   # kHandshakeTimeout


# --- Small helpers ----------------------------------------------------------

def say(text):
    """Print without ever failing on a character the terminal cannot encode.

    Python 2 encodes stdout with whatever the locale says, and an old Mac with
    no LANG set says ASCII — so a message or a device name with Chinese in it
    would raise UnicodeEncodeError inside the print, killing the thread that
    received it. Replacing the unprintable characters is the right trade for a
    console log.
    """
    try:
        print(text)
    except (UnicodeEncodeError, UnicodeDecodeError):
        if isinstance(text, unicode):
            print(text.encode('utf-8'))
        else:
            print(text)
    sys.stdout.flush()


def log(area, message):
    say('[%s] %s' % (area, message))


def json_bytes(obj):
    """JSON as UTF-8 bytes, the way Dart's jsonEncode writes it.

    ``ensure_ascii=False`` matters: device names are user text, and the app
    writes them as UTF-8 rather than as escapes. Compact separators only keep
    the datagram small — both sides parse either form.
    """
    text = json.dumps(obj, ensure_ascii=False, separators=(',', ':'))
    if isinstance(text, unicode):
        return text.encode('utf-8')
    return text


def as_text(value):
    """argv and JSON strings, as unicode on both Pythons."""
    if isinstance(value, unicode):
        return value
    return value.decode('utf-8', 'replace')


def encode_frame(header, payload=None):
    """``uint32 BE headerLen | JSON header | payload`` — design.md §4.2.

    ``size`` is the frame layer's own field and is whatever the payload is; the
    caller never sets it.
    """
    fields = dict(header)
    fields.pop('size', None)
    if payload:
        fields['size'] = len(payload)
    body = json_bytes(fields)
    if len(body) > MAX_FRAME_HEADER:
        raise ValueError('frame header of %d bytes exceeds the cap' % len(body))
    return struct.pack('>I', len(body)) + body + (payload or b'')


class FrameReader(object):
    """Reassembles frames from a stream that arrives in arbitrary pieces."""

    def __init__(self, sock):
        self.sock = sock
        self.buffer = b''

    def read(self):
        """The next ``(header, payload)``, or None when the peer closed."""
        while True:
            if len(self.buffer) >= 4:
                header_len = struct.unpack('>I', self.buffer[:4])[0]
                if header_len > MAX_FRAME_HEADER:
                    raise ValueError(
                        'header length %d exceeds the cap' % header_len)
                if len(self.buffer) >= 4 + header_len:
                    raw = self.buffer[4:4 + header_len]
                    header = json.loads(raw.decode('utf-8'))
                    if not isinstance(header, dict) or 'type' not in header:
                        raise ValueError('header is not an object with a type')
                    size = header.get('size', 0)
                    if not isinstance(size, int) or size < 0:
                        raise ValueError('bad frame size %r' % (size,))
                    if len(self.buffer) >= 4 + header_len + size:
                        payload = self.buffer[4 + header_len:4 + header_len + size]
                        self.buffer = self.buffer[4 + header_len + size:]
                        return header, payload
            chunk = self.sock.recv(65536)
            if not chunk:
                return None
            self.buffer += chunk


def safe_name(name):
    """The last path component, stripped of what cannot be a file name.

    A simplified `SafeName`: the peer's ``name`` is never trusted as a path —
    design.md §4.6 requires the basename only, so ``../../etc/passwd`` becomes
    ``passwd``. Length is capped well above any real name.
    """
    name = as_text(name).replace('\\', '/').split('/')[-1]
    cleaned = []
    for ch in name:
        if ch < u' ' or ch in u'<>:"/\\|?*':
            continue
        cleaned.append(ch)
    name = u''.join(cleaned).strip().rstrip(u'.')
    stem = name.split(u'.')[0].upper()
    if stem in (u'CON', u'PRN', u'AUX', u'NUL') or (
            len(stem) == 4 and stem[:3] in (u'COM', u'LPT')
            and stem[3] in u'123456789'):
        name = u'_' + name
    if not name or name in (u'.', u'..'):
        name = u'unnamed'
    return name[:200]


def unique_path(directory, name):
    """``name``, or ``name (1)``, ... so an arrival never overwrites a file."""
    target = os.path.join(directory, name)
    if not os.path.exists(target):
        return target
    stem, extension = os.path.splitext(name)
    index = 1
    while True:
        target = os.path.join(directory, '%s (%d)%s' % (stem, index, extension))
        if not os.path.exists(target):
            return target
        index += 1


# --- One control connection ------------------------------------------------

class ControlConnection(object):
    """A long-lived ``role: control`` socket to one peer — design.md §4.4."""

    def __init__(self, app, sock, reader, peer_id, initiated_by_me):
        self.app = app
        self.sock = sock
        self.reader = reader
        self.peer_id = peer_id
        self.initiated_by_me = initiated_by_me
        self.send_lock = threading.Lock()
        self.closed = False
        self.thread = threading.Thread(target=self._loop)
        self.thread.daemon = True
        self.thread.start()

    def send(self, header, payload=None):
        if self.closed:
            return False
        try:
            with self.send_lock:
                self.sock.sendall(encode_frame(header, payload))
            return True
        except (socket.error, ValueError) as error:
            self.app.log('conn', 'send to %s failed: %s' % (self.peer_id[:8], error))
            self.close()
            return False

    def _loop(self):
        try:
            while True:
                frame = self.reader.read()
                if frame is None:
                    break
                self.app.on_frame(self, frame[0], frame[1])
        except (socket.error, ValueError) as error:
            if not self.closed:
                self.app.log('conn', 'connection to %s broke: %s'
                             % (self.peer_id[:8], error))
        finally:
            self.close()

    def close(self):
        if self.closed:
            return
        self.closed = True
        try:
            self.sock.close()
        except socket.error:
            pass
        self.app.connection_closed(self)


# --- The peer --------------------------------------------------------------

class App(object):
    def __init__(self, options):
        self.name = as_text(options.name)[:MAX_NAME_LENGTH]
        self.port = options.port
        self.discovery_port = options.discovery_port
        self.device_id = options.id
        self.inbox = options.inbox
        self.decline = options.decline
        self.verbose = options.verbose

        self.peers = {}            # device id -> {name, device, icon, os, ip, port, seen}
        self.controls = {}         # device id -> ControlConnection
        self.lock = threading.RLock()
        self.running = True

        self.received_messages = set()
        self.pending_messages = {}   # msgId -> Event
        self.pending_offers = {}     # xferId -> {event, accepted, reason}
        self.pending_receipts = {}   # xferId -> Event
        self.incoming = {}           # xferId -> {target, part, total, received, fh}
        self.incoming_lock = threading.Lock()

        self.udp = None
        self.udp_sender = None
        self.server = None

    # -- logging ----------------------------------------------------------

    def log(self, area, message):
        log(area, message)

    # -- discovery (UDP) — design.md §4.1 ---------------------------------

    def start(self):
        self._bind_udp()
        self._bind_tcp()
        t = threading.Thread(target=self._announce_loop)
        t.daemon = True
        t.start()
        t = threading.Thread(target=self._heartbeat_loop)
        t.daemon = True
        t.start()

    def _bind_udp(self):
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        if hasattr(socket, 'SO_REUSEPORT'):
            try:
                sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEPORT, 1)
            except socket.error:
                pass
        try:
            sock.bind(('', self.discovery_port))
        except socket.error as error:
            raise SystemExit(
                'cannot bind UDP %d: %s\n'
                'The app (or another copy of this script) may be using it. '
                'Use --discovery-port to move this one, but note that a peer on '
                'a different UDP port will not hear the others.'
                % (self.discovery_port, error))
        membership = struct.pack('4s4s',
                                 socket.inet_aton(MULTICAST_GROUP),
                                 socket.inet_aton('0.0.0.0'))
        try:
            sock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, membership)
        except socket.error as error:
            self.log('disc', 'could not join %s (%s); broadcast may still work'
                     % (MULTICAST_GROUP, error))
        self.udp = sock
        t = threading.Thread(target=self._udp_loop)
        t.daemon = True
        t.start()

    def _sender(self):
        if self.udp_sender is None:
            sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
            sock.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 1)
            self.udp_sender = sock
        return self.udp_sender

    def _announce(self, kind='announce', port=None):
        packet = {
            'v': PROTOCOL_VERSION,
            'type': kind,
            'id': self.device_id,
            'ts': int(time.time()),
            'port': self.port if port is None else port,
        }
        if kind == 'announce':
            packet['name'] = self.name
            packet['device'] = 'windows'
            packet['icon'] = 'desktop'
            packet['os'] = 'macOS (legacy peer)'
        return json_bytes(packet)

    def _send_to_network(self, body):
        sock = self._sender()
        for address in (MULTICAST_GROUP, BROADCAST_ADDRESS):
            try:
                sock.sendto(body, (address, self.discovery_port))
            except socket.error as error:
                self.log('disc', 'send to %s failed: %s' % (address, error))

    def _announce_loop(self):
        # A probe on the way up, then announces — the app's own start burst.
        self._send_to_network(self._announce('probe'))
        self._send_to_network(self._announce())
        while self.running:
            time.sleep(ANNOUNCE_INTERVAL)
            if not self.running:
                break
            self._send_to_network(self._announce())

    def _udp_loop(self):
        while self.running:
            try:
                data, address = self.udp.recvfrom(4096)
            except socket.error:
                break
            try:
                packet = json.loads(data.decode('utf-8'))
            except (ValueError, UnicodeDecodeError):
                continue
            if not isinstance(packet, dict):
                continue
            if packet.get('v') != PROTOCOL_VERSION:
                continue
            if packet.get('id') == self.device_id:
                continue
            kind = packet.get('type')
            if kind == 'bye':
                with self.lock:
                    self.peers.pop(packet.get('id'), None)
                continue
            if kind == 'probe':
                # A probe is the one packet that always draws a unicast answer.
                # It goes to the prober's *discovery* port — the packet's
                # `port` is its TCP port, which is a different question.
                try:
                    self._sender().sendto(
                        self._announce(), (address[0], self.discovery_port))
                except socket.error:
                    pass
                continue
            if kind != 'announce':
                continue

            peer_id = packet.get('id')
            name = packet.get('name')
            if not isinstance(peer_id, string_types) or not isinstance(name, string_types):
                continue
            with self.lock:
                known = peer_id in self.peers
                self.peers[peer_id] = {
                    'id': peer_id,
                    'name': name,
                    'device': packet.get('device'),
                    'icon': packet.get('icon'),
                    'os': packet.get('os'),
                    'ip': address[0],
                    'port': packet.get('port') or self.discovery_port,
                    'seen': time.time(),
                }
            if not known:
                self.log('disc', 'found %s at %s:%d'
                         % (name, address[0], packet.get('port') or 0))
            # Answer an announce with a unicast one so both sides converge.
            try:
                self._sender().sendto(self._announce(), (address[0], self.discovery_port))
            except socket.error:
                pass

    # -- TCP — design.md §4.4 ---------------------------------------------

    def _bind_tcp(self):
        server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        try:
            server.bind(('', self.port))
        except socket.error as error:
            raise SystemExit('cannot listen on TCP %d: %s' % (self.port, error))
        server.listen(8)
        self.server = server
        t = threading.Thread(target=self._accept_loop)
        t.daemon = True
        t.start()

    def _accept_loop(self):
        while self.running:
            try:
                sock, address = self.server.accept()
            except socket.error:
                break
            t = threading.Thread(target=self._handshake, args=(sock, address))
            t.daemon = True
            t.start()

    def _hello(self, role, xfer_id=None):
        header = {
            'type': 'hello',
            'role': role,
            'deviceId': self.device_id,
            'name': self.name,
            'device': 'windows',
            'icon': 'desktop',
            'port': self.port,
            'version': PROTOCOL_VERSION,
            'caps': [],
        }
        if xfer_id:
            header['xferId'] = xfer_id
        return header

    def _handshake(self, sock, address):
        sock.settimeout(HANDSHAKE_TIMEOUT)
        reader = FrameReader(sock)
        try:
            frame = reader.read()
        except (socket.error, ValueError) as error:
            self.log('conn', 'handshake from %s failed: %s' % (address[0], error))
            sock.close()
            return
        if frame is None:
            sock.close()
            return
        header = frame[0]
        if header.get('type') != 'hello':
            self.log('conn', 'first frame from %s was %r, not hello'
                     % (address[0], header.get('type')))
            sock.close()
            return
        sock.settimeout(None)
        peer_id = header.get('deviceId')
        if not peer_id:
            sock.close()
            return
        with self.lock:
            peer = self.peers.get(peer_id)
            if peer is None:
                self.peers[peer_id] = {
                    'id': peer_id,
                    'name': header.get('name') or peer_id,
                    'device': header.get('device'),
                    'icon': header.get('icon'),
                    'os': None,
                    'ip': address[0],
                    'port': header.get('port') or self.discovery_port,
                    'seen': time.time(),
                }

        role = header.get('role')
        if role == 'data':
            self._handle_data(sock, address, header, reader)
            return

        # Answer the hello, echoing the role (and the transfer, for data).
        try:
            sock.sendall(encode_frame(self._hello('control')))
        except socket.error:
            sock.close()
            return
        connection = ControlConnection(self, sock, reader, peer_id, False)
        self.register(connection)

    def register(self, connection):
        """Keeps the connection initiated by the smaller device id — §4.4."""
        peer_id = connection.peer_id
        want_mine = self.device_id < peer_id
        with self.lock:
            existing = self.controls.get(peer_id)
            if existing is not None and not existing.closed:
                if existing.initiated_by_me == connection.initiated_by_me:
                    connection.close()
                    return
                if connection.initiated_by_me != want_mine:
                    connection.close()
                    return
                existing.close()
            self.controls[peer_id] = connection
        self.log('conn', 'control connection to %s up' % self._peer_name(peer_id))

    def connection_closed(self, connection):
        with self.lock:
            if self.controls.get(connection.peer_id) is connection:
                del self.controls[connection.peer_id]

    def ensure_control(self, peer_id):
        with self.lock:
            existing = self.controls.get(peer_id)
            if existing is not None and not existing.closed:
                return existing
            peer = self.peers.get(peer_id)
        if peer is None:
            return None
        try:
            sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            sock.settimeout(CONNECT_TIMEOUT)
            sock.connect((peer['ip'], peer['port']))
            sock.sendall(encode_frame(self._hello('control')))
            sock.settimeout(HANDSHAKE_TIMEOUT)
            reader = FrameReader(sock)
            frame = reader.read()
            sock.settimeout(None)
            if frame is None or frame[0].get('type') != 'hello':
                sock.close()
                return None
        except (socket.error, ValueError) as error:
            self.log('conn', 'dial %s failed: %s' % (self._peer_name(peer_id), error))
            return None
        connection = ControlConnection(self, sock, reader, peer_id, True)
        self.register(connection)
        return connection

    # -- frames ------------------------------------------------------------

    def on_frame(self, connection, header, payload):
        kind = header.get('type')
        if self.verbose:
            self.log('frame', '%s <- %s' % (kind, self._peer_name(connection.peer_id)))
        if kind == 'msg':
            self._on_message(connection, header)
        elif kind == 'msg_ack':
            event = self.pending_messages.get(header.get('msgId'))
            if event is not None:
                event.set()
        elif kind == 'ping':
            connection.send({'type': 'pong', 'ts': int(time.time() * 1000)})
        elif kind == 'file_offer':
            self._on_file_offer(connection, header)
        elif kind == 'file_accept':
            pending = self.pending_offers.get(header.get('xferId'))
            if pending is not None:
                pending['accepted'] = True
                pending['resumeFrom'] = header.get('resumeFrom') or 0
                pending['event'].set()
        elif kind == 'file_reject':
            pending = self.pending_offers.get(header.get('xferId'))
            if pending is not None:
                pending['accepted'] = False
                pending['reason'] = header.get('reason')
                pending['event'].set()
        elif kind == 'file_done':
            self._on_file_done(connection, header)
        elif kind == 'file_cancel':
            pending = self.pending_offers.get(header.get('xferId'))
            if pending is not None:
                pending['accepted'] = False
                pending['reason'] = 'cancelled'
                pending['event'].set()
            with self.incoming_lock:
                self.incoming.pop(header.get('xferId'), None)
        elif kind in ('xfer_done', 'pong', 'bye'):
            if kind == 'bye':
                connection.close()
        else:
            self.log('frame', 'ignoring unknown frame %r — §4.3' % (kind,))

    def _on_message(self, connection, header):
        msg_id = header.get('msgId')
        text = header.get('text')
        if not msg_id or not isinstance(text, unicode):
            return
        if msg_id in self.received_messages:
            connection.send({'type': 'msg_ack', 'msgId': msg_id,
                             'ts': int(time.time() * 1000)})
            return
        self.received_messages.add(msg_id)
        if len(self.received_messages) > 1000:
            self.received_messages.pop()
        say('\n<%s> %s' % (self._peer_name(connection.peer_id), text))
        connection.send({'type': 'msg_ack', 'msgId': msg_id,
                         'ts': int(time.time() * 1000)})

    # -- receiving a file — design.md §4.6 ---------------------------------

    def _on_file_offer(self, connection, header):
        xfer_id = header.get('xferId')
        name = header.get('name')
        total = header.get('totalSize', 0)
        if not xfer_id or not name:
            return
        if header.get('isDir'):
            # A folder is a different feature, and saying so is a sentence the
            # app already knows how to show (§4.3's RejectReason).
            self.log('file', 'declined folder %s from %s'
                     % (as_text(name), self._peer_name(connection.peer_id)))
            connection.send({'type': 'file_reject', 'xferId': xfer_id,
                             'reason': 'unsupported'})
            return
        if self.decline:
            connection.send({'type': 'file_reject', 'xferId': xfer_id,
                             'reason': 'declined'})
            return

        if not os.path.isdir(self.inbox):
            os.makedirs(self.inbox)
        target = unique_path(self.inbox, safe_name(name))
        with self.incoming_lock:
            self.incoming[xfer_id] = {
                'target': target,
                'part': target + '.part',
                'total': total,
                'received': 0,
                'handle': None,
                # Set by the data thread when its socket reaches EOF. The
                # sender's `file_done` travels on the *control* connection, so
                # it can overtake the last chunks still queued on the data
                # socket; finishing on its arrival alone would rename a file
                # that is still being written.
                'done': threading.Event(),
            }
        connection.send({'type': 'file_accept', 'xferId': xfer_id, 'resumeFrom': 0})
        self.log('file', 'accepting %s (%d bytes) from %s'
                 % (as_text(name), total, self._peer_name(connection.peer_id)))

    def _handle_data(self, sock, address, header, reader):
        xfer_id = header.get('xferId')
        with self.incoming_lock:
            entry = self.incoming.get(xfer_id)
        if entry is None:
            self.log('file', 'data connection for unknown transfer %r; closing'
                     % (xfer_id,))
            sock.close()
            return
        try:
            # Echo the role and the transfer, as the app's own receiver does.
            sock.sendall(encode_frame(self._hello('data', xfer_id)))
            while True:
                frame = reader.read()
                if frame is None:
                    break
                data_header, payload = frame
                if data_header.get('type') != 'file_data':
                    continue
                if data_header.get('xferId') != xfer_id:
                    continue
                offset = data_header.get('offset')
                if offset != entry['received']:
                    raise ValueError(
                        'chunk at %r, expected %d — the stream has a hole'
                        % (offset, entry['received']))
                if entry['handle'] is None:
                    entry['handle'] = open(entry['part'], 'wb')
                entry['handle'].write(payload)
                entry['received'] += len(payload)
        except (socket.error, ValueError, IOError) as error:
            entry['error'] = error
            self.log('file', 'receiving failed: %s' % error)
        finally:
            entry['done'].set()
            try:
                sock.close()
            except socket.error:
                pass

    def _on_file_done(self, connection, header):
        xfer_id = header.get('xferId')
        with self.incoming_lock:
            entry = self.incoming.pop(xfer_id, None)
        if entry is None:
            event = self.pending_receipts.get(xfer_id)
            if event is not None:
                event.set()
            return

        # Wait for the data socket to drain before touching the file. The
        # sender closes it right after the last chunk, so this is bounded by
        # the wire, not by a guess; the deadline is there for a peer that went
        # away mid-file.
        deadline = time.time() + RECEIPT_TIMEOUT
        while (entry['received'] < entry['total']
               and not entry['done'].is_set()
               and time.time() < deadline):
            time.sleep(0.02)

        if entry['handle'] is not None:
            entry['handle'].close()
        if entry['received'] != entry['total']:
            self.log('file', 'incomplete: %d of %d bytes; giving up on %s'
                     % (entry['received'], entry['total'], entry['target']))
            try:
                os.remove(entry['part'])
            except OSError:
                pass
            connection.send({'type': 'file_reject', 'xferId': xfer_id,
                             'reason': 'cancelled'})
            return
        if entry['received'] == 0:
            open(entry['part'], 'wb').close()
        os.rename(entry['part'], entry['target'])
        self.log('file', 'received %s' % entry['target'])
        # The receipt: the only thing that tells the sender it landed.
        connection.send({'type': 'file_done', 'xferId': xfer_id})

    # -- sending — messages and one file ----------------------------------

    def send_message(self, peer_id, text):
        connection = self.ensure_control(peer_id)
        if connection is None:
            say('cannot reach %s' % self._peer_name(peer_id))
            return
        msg_id = str(uuid.uuid4())
        event = threading.Event()
        self.pending_messages[msg_id] = event
        connection.send({'type': 'msg', 'msgId': msg_id,
                         'ts': int(time.time() * 1000),
                         'text': as_text(text)})
        if event.wait(10.0):
            say('delivered to %s' % self._peer_name(peer_id))
        else:
            say('no receipt from %s (10s)' % self._peer_name(peer_id))
        self.pending_messages.pop(msg_id, None)

    def send_file(self, peer_id, path):
        if not os.path.isfile(path):
            say('no such file: %s' % path)
            return
        size = os.path.getsize(path)
        name = os.path.basename(path)
        connection = self.ensure_control(peer_id)
        if connection is None:
            say('cannot reach %s' % self._peer_name(peer_id))
            return

        xfer_id = str(uuid.uuid4())
        pending = {'event': threading.Event(), 'accepted': None, 'reason': None}
        self.pending_offers[xfer_id] = pending
        connection.send({
            'type': 'file_offer',
            'xferId': xfer_id,
            'name': name,
            'totalSize': size,
            'mtime': int(os.path.getmtime(path) * 1000),
        })
        if not pending['event'].wait(OFFER_TIMEOUT):
            say('%s did not answer the offer' % self._peer_name(peer_id))
            self.pending_offers.pop(xfer_id, None)
            return
        self.pending_offers.pop(xfer_id, None)
        if not pending['accepted']:
            say('%s declined (%s)' % (self._peer_name(peer_id), pending['reason']))
            return

        # Bytes go on a socket of their own — design.md §4.6.
        if size > 0:
            with self.lock:
                peer = self.peers.get(peer_id)
            if peer is None:
                say('lost %s before the transfer started' % self._peer_name(peer_id))
                return
            data = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            data.settimeout(CONNECT_TIMEOUT)
            try:
                data.connect((peer['ip'], peer['port']))
                data.sendall(encode_frame(self._hello('data', xfer_id)))
                answer = FrameReader(data).read()
                if answer is None or answer[0].get('type') != 'hello':
                    raise ValueError('the peer did not answer the data hello')
                data.settimeout(None)
                sent = 0
                with open(path, 'rb') as handle:
                    while sent < size:
                        chunk = handle.read(CHUNK_SIZE)
                        if not chunk:
                            break
                        data.sendall(encode_frame({
                            'type': 'file_data',
                            'xferId': xfer_id,
                            'offset': sent,
                            'eof': sent + len(chunk) >= size,
                        }, chunk))
                        sent += len(chunk)
                data.close()
            except (socket.error, ValueError, IOError) as error:
                self.log('file', 'sending %s failed: %s' % (name, error))
                try:
                    data.close()
                except socket.error:
                    pass
                return

        receipt = threading.Event()
        self.pending_receipts[xfer_id] = receipt
        connection.send({'type': 'file_done', 'xferId': xfer_id})
        if receipt.wait(RECEIPT_TIMEOUT):
            say('sent %s (%d bytes)' % (name, size))
        else:
            say('%s did not confirm %s' % (self._peer_name(peer_id), name))
        self.pending_receipts.pop(xfer_id, None)

    # -- housekeeping ------------------------------------------------------

    def _heartbeat_loop(self):
        while self.running:
            time.sleep(HEARTBEAT_INTERVAL)
            if not self.running:
                break
            with self.lock:
                connections = list(self.controls.values())
            for connection in connections:
                connection.send({'type': 'ping', 'ts': int(time.time() * 1000)})

    def prune(self):
        """Forget peers that stopped announcing — §4.1's table."""
        now = time.time()
        with self.lock:
            for peer_id in list(self.peers.keys()):
                age = now - self.peers[peer_id]['seen']
                if age > PEER_REMOVE_AFTER:
                    del self.peers[peer_id]

    def _peer_name(self, peer_id):
        with self.lock:
            peer = self.peers.get(peer_id)
        if peer is None:
            return peer_id[:8]
        return peer['name']

    def resolve(self, who):
        """A number from ``list``, an id prefix, or part of a name."""
        who = as_text(who)
        with self.lock:
            peers = list(self.peers.values())
        peers.sort(key=lambda p: p['name'].lower())
        if not peers:
            return None
        if who.isdigit():
            index = int(who) - 1
            if 0 <= index < len(peers):
                return peers[index]['id']
            return None
        matches = [p for p in peers
                   if p['id'].startswith(who) or who.lower() in p['name'].lower()]
        if len(matches) == 1:
            return matches[0]['id']
        if len(matches) > 1:
            say('%r matches %d devices; be more specific' % (who, len(matches)))
        return None

    def list_peers(self):
        self.prune()
        with self.lock:
            peers = list(self.peers.values())
        peers.sort(key=lambda p: p['name'].lower())
        if not peers:
            print('no devices yet. Announcements go out every %d seconds; '
                  'is the other device on this network?' % int(ANNOUNCE_INTERVAL))
            return
        now = time.time()
        for index, peer in enumerate(peers):
            online = now - peer['seen'] <= PEER_OFFLINE_AFTER
            say('%d. %s  %s%s  %s:%d  %s'
                  % (index + 1, peer['name'],
                     '' if online else '(offline) ',
                     peer['id'][:8], peer['ip'], peer['port'],
                     peer['os'] or peer['device'] or ''))

    def shutdown(self):
        self.running = False
        for peer_id in list(self.peers.keys()):
            try:
                body = json_bytes({
                    'v': PROTOCOL_VERSION, 'type': 'bye',
                    'id': self.device_id, 'ts': int(time.time()),
                    'port': self.port,
                })
                self._send_to_network(body)
            except socket.error:
                pass
            break
        with self.lock:
            connections = list(self.controls.values())
        for connection in connections:
            connection.close()


def main():
    parser = argparse.ArgumentParser(
        description='A headless Feijian peer for machines Flutter cannot run on.')
    parser.add_argument('--name', default=socket.gethostname()[:MAX_NAME_LENGTH])
    parser.add_argument('--port', type=int, default=DEFAULT_PORT)
    parser.add_argument('--discovery-port', type=int, default=DEFAULT_PORT)
    parser.add_argument('--id', default=str(uuid.uuid4()))
    parser.add_argument('--inbox', default=os.path.join('.', 'feijian-inbox'))
    parser.add_argument('--decline', action='store_true',
                        help='refuse every file offer instead of accepting it')
    parser.add_argument('--verbose', action='store_true')
    options = parser.parse_args()

    app = App(options)
    try:
        app.start()
    except SystemExit:
        raise
    say('Feijian legacy peer "%s"' % app.name)
    print('  id   %s' % app.device_id)
    print('  tcp  %d   udp %d' % (app.port, app.discovery_port))
    say('  inbox %s' % os.path.abspath(app.inbox))
    print('  type "help" for commands')

    try:
        while True:
            try:
                line = input('> ')
            except EOFError:
                break
            line = line.strip()
            if not line:
                continue
            parts = line.split(None, 2)
            command = parts[0].lower()
            if command in ('quit', 'exit'):
                break
            elif command == 'help':
                print('list | send <who> <text> | file <who> <path> | '
                      'connect <who> | quit')
            elif command == 'list':
                app.list_peers()
            elif command == 'connect' and len(parts) >= 2:
                peer_id = app.resolve(parts[1])
                if peer_id is None:
                    print('no such device; try "list"')
                elif app.ensure_control(peer_id) is None:
                    print('could not connect')
            elif command == 'send' and len(parts) >= 3:
                peer_id = app.resolve(parts[1])
                if peer_id is None:
                    print('no such device; try "list"')
                else:
                    app.send_message(peer_id, parts[2])
            elif command == 'file' and len(parts) >= 3:
                peer_id = app.resolve(parts[1])
                if peer_id is None:
                    print('no such device; try "list"')
                else:
                    app.send_file(peer_id, parts[2])
            else:
                print('unknown command; try "help"')
    except KeyboardInterrupt:
        print()
    finally:
        app.shutdown()


if __name__ == '__main__':
    main()
