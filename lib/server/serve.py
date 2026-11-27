# Small local web server for SightLines, with the phone remote.
# Serves this folder to this computer and to phones on the same Wi-Fi or router. Nothing goes online.
#
#   /            the wall (open on the Mac itself, at http://localhost:8765/)
#   /remote      the phone control page
#   /api/...     how the wall and the phone talk to each other through this server
import functools, http.server, json, os, socket, subprocess, sys, threading, time
from urllib.parse import urlparse, parse_qs

port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PIN_FILE = os.path.join(root, 'REMOTE-PIN.txt')
SETTINGS_FILE = os.path.join(root, 'saved-settings.json')
STOP_FLAG = os.path.join(root, 'lib', 'server', '.wall-stopped')
WALL_LOOP = os.path.join(root, 'lib', 'server', 'wall-loop.sh')
WALL_PID = os.path.join(root, 'lib', 'server', '.wall-loop.pid')
BROWSER_FILE = os.path.join(root, 'WALL-BROWSER.txt')

lock = threading.Lock()
wall = {'state': None, 'config': None, 'schema': None, 'seen': 0}
queue = []
saved_text = None


def read_pin():
    try:
        with open(PIN_FILE) as f:
            for line in f:
                line = line.strip()
                if line and not line.startswith('#'):
                    return line
    except OSError:
        pass
    return '2026'


def load_settings():
    global saved_text
    try:
        with open(SETTINGS_FILE) as f:
            saved_text = f.read()
    except OSError:
        saved_text = '{}'


def save_settings(config):
    """Keeps the wall's settings in a file on the Mac, so they survive a restart and any browser."""
    global saved_text
    text = json.dumps(config, indent=1, sort_keys=True)
    if text == saved_text:
        return
    saved_text = text
    try:
        tmp = SETTINGS_FILE + '.tmp'
        with open(tmp, 'w') as f:
            f.write(text)
        os.replace(tmp, SETTINGS_FILE)
    except OSError:
        pass


def addresses():
    """The addresses a phone can use to reach this Mac."""
    urls, seen = [], set()
    def add(host):
        if host and host not in seen and not host.startswith('127.') and not host.startswith('169.254.'):
            seen.add(host)
            urls.append(f'http://{host}:{port}/remote')
    try:
        name = subprocess.run(['scutil', '--get', 'LocalHostName'], capture_output=True, text=True, timeout=2).stdout.strip()
        if name:
            add(name + '.local')
    except Exception:
        pass
    for iface in ('en0', 'en1', 'en2', 'en3', 'en4', 'en5', 'en6', 'en7', 'en8'):
        try:
            ip = subprocess.run(['ipconfig', 'getifaddr', iface], capture_output=True, text=True, timeout=2).stdout.strip()
            add(ip)
        except Exception:
            break
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(('10.254.254.254', 1))   # no packet is sent: this only asks which network would be used
        add(s.getsockname()[0])
        s.close()
    except Exception:
        pass
    try:
        out = subprocess.run(['hostname', '-I'], capture_output=True, text=True, timeout=2).stdout.split()
        for ip in out:
            if '.' in ip:
                add(ip)
    except Exception:
        pass
    return urls


def wall_running():
    """Whether the keeper that holds the wall open full screen is running."""
    try:
        with open(WALL_PID) as f:
            os.kill(int(f.read().strip()), 0)
        return True
    except Exception:
        return False


def close_wall_browser():
    subprocess.run(['pkill', '-f', 'SightLines Wall'])            # the wall's own Chrome
    try:
        with open(BROWSER_FILE) as f:
            safari = any(l.strip().lower() == 'safari' for l in f if not l.startswith('#'))
    except OSError:
        safari = True
    if safari:
        subprocess.run(['osascript', '-e', 'tell application "Safari" to quit'])


def system_command(name):
    """The few things the server does itself, on the Mac, when the phone asks."""
    if name == 'wall_stop':
        open(STOP_FLAG, 'w').close()
        close_wall_browser()
    elif name in ('wall_start', 'wall_restart'):
        if os.path.exists(STOP_FLAG):
            os.remove(STOP_FLAG)
        if name == 'wall_restart':
            close_wall_browser()          # the keeper opens it again within a few seconds
            time.sleep(1)
        if not wall_running():
            subprocess.Popen(['/bin/bash', WALL_LOOP], cwd=root, start_new_session=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif name == 'shutdown':
        subprocess.Popen(['osascript', '-e', 'tell application "System Events" to shut down'])
    elif name == 'restart_mac':
        subprocess.Popen(['osascript', '-e', 'tell application "System Events" to restart'])


SYSTEM = {'wall_stop', 'wall_start', 'wall_restart', 'shutdown', 'restart_mac'}


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm',
        '.task': 'application/octet-stream', '.woff2': 'font/woff2', '.json': 'application/json',
        '.html': 'text/html'
    }

    def end_headers(self):
        # never let the browser keep an old copy: a new version must always load in full
        self.send_header('Cache-Control', 'no-store, max-age=0')
        super().end_headers()

    def log_message(self, *args):
        pass

    def send_json(self, obj, status=200):
        body = json.dumps(obj).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def from_this_mac(self):
        return self.client_address[0] in ('127.0.0.1', '::1', '::ffff:127.0.0.1')

    def read_body(self):
        n = int(self.headers.get('Content-Length') or 0)
        if n <= 0 or n > 2_000_000:
            return {}
        try:
            return json.loads(self.rfile.read(n))
        except ValueError:
            return {}

    def do_GET(self):
        u = urlparse(self.path)
        if u.path in ('/remote', '/remote/'):
            self.path = '/remote.html'
            return super().do_GET()
        if u.path == '/api/info':
            return self.send_json({'urls': addresses()})
        if u.path == '/api/settings':
            if not self.from_this_mac():
                return self.send_json({'error': 'only the wall reads this'}, 403)
            with lock:
                return self.send_json(json.loads(saved_text or '{}'))
        if u.path == '/api/state':
            pin = (parse_qs(u.query).get('pin') or [''])[0]
            if pin != read_pin():
                return self.send_json({'error': 'wrong PIN'}, 403)
            with lock:
                age = (time.time() - wall['seen']) * 1000 if wall['seen'] else None
                return self.send_json({'ok': True, 'age': age, 'state': wall['state'], 'config': wall['config'],
                                       'schema': wall['schema'], 'running': wall_running() or (age is not None and age < 3000)})
        if u.path.startswith('/api/'):
            return self.send_json({'error': 'not found'}, 404)
        # the PIN and the saved settings are never handed out as files
        name = os.path.basename(u.path).lower()
        if name in ('remote-pin.txt', 'saved-settings.json', 'saved-settings.json.tmp') or name.startswith('.'):
            return self.send_json({'error': 'not found'}, 404)
        return super().do_GET()

    def do_HEAD(self):
        name = os.path.basename(urlparse(self.path).path).lower()
        if name in ('remote-pin.txt', 'saved-settings.json') or name.startswith('.'):
            self.send_response(404)
            self.end_headers()
            return
        return super().do_HEAD()

    def do_POST(self):
        u = urlparse(self.path)
        body = self.read_body()
        if u.path == '/api/wall':
            # the wall, on this Mac, reports how it is and picks up what the phone asked for
            if not self.from_this_mac():
                return self.send_json({'error': 'only the wall posts here'}, 403)
            with lock:
                wall['seen'] = time.time()
                if body.get('state') is not None:
                    wall['state'] = body['state']
                if isinstance(body.get('config'), dict):
                    wall['config'] = body['config']
                    save_settings(body['config'])
                if body.get('schema') is not None:
                    wall['schema'] = body['schema']
                cmds = queue[:]
                queue.clear()
                need = wall['schema'] is None
            return self.send_json({'cmds': cmds, 'needSchema': need})
        if u.path == '/api/cmd':
            if str(body.get('pin', '')) != read_pin():
                return self.send_json({'error': 'wrong PIN'}, 403)
            cmds = body.get('cmds') or []
            if not isinstance(cmds, list):
                return self.send_json({'error': 'bad request'}, 400)
            for c in cmds[:200]:
                if isinstance(c, dict) and c.get('system') in SYSTEM:
                    threading.Thread(target=system_command, args=(c['system'],), daemon=True).start()
                elif isinstance(c, dict):
                    with lock:
                        # a newer value for the same setting replaces one still waiting
                        if 'set' in c:
                            queue[:] = [q for q in queue if q.get('set') != c['set']]
                        queue.append(c)
                        del queue[:-500]
            return self.send_json({'ok': True})
        return self.send_json({'error': 'not found'}, 404)


load_settings()
if not os.path.exists(PIN_FILE):
    try:
        with open(PIN_FILE, 'w') as f:
            f.write('# The PIN for the phone remote. Change the number below, save, and it works at once.\n2026\n')
    except OSError:
        pass

http.server.ThreadingHTTPServer.allow_reuse_address = True
server = http.server.ThreadingHTTPServer(('0.0.0.0', port), functools.partial(Handler, directory=root))
server.serve_forever()
