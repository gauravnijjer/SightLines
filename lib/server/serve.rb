# Small local web server for SightLines with the phone remote, for Macs without Python.
# Uses only Ruby's built-in parts, so it works on the Ruby every Mac comes with.
# Serves this folder to this computer and to phones on the same Wi-Fi or router. Nothing goes online.
#
#   /            the wall (open on the Mac itself, at http://localhost:8765/)
#   /remote      the phone control page
#   /api/...     how the wall and the phone talk to each other through this server
require 'socket'
require 'json'

PORT = (ARGV[0] || 8765).to_i
ROOT = File.expand_path('../..', __dir__)
PIN_FILE = File.join(ROOT, 'REMOTE-PIN.txt')
SETTINGS_FILE = File.join(ROOT, 'saved-settings.json')
STOP_FLAG = File.join(ROOT, 'lib', 'server', '.wall-stopped')
WALL_LOOP = File.join(ROOT, 'lib', 'server', 'wall-loop.sh')
WALL_PID = File.join(ROOT, 'lib', 'server', '.wall-loop.pid')
BROWSER_FILE = File.join(ROOT, 'WALL-BROWSER.txt')
TYPES = {
  '.html' => 'text/html; charset=utf-8', '.js' => 'text/javascript', '.mjs' => 'text/javascript',
  '.wasm' => 'application/wasm', '.task' => 'application/octet-stream', '.woff2' => 'font/woff2',
  '.json' => 'application/json', '.css' => 'text/css', '.png' => 'image/png', '.txt' => 'text/plain; charset=utf-8',
  '.svg' => 'image/svg+xml', '.ico' => 'image/x-icon'
}
SYSTEM = %w[wall_stop wall_start wall_restart shutdown restart_mac]

LOCK = Mutex.new
WALL = { 'state' => nil, 'config' => nil, 'schema' => nil, 'seen' => nil }
QUEUE = []
$saved_text = File.exist?(SETTINGS_FILE) ? (File.read(SETTINGS_FILE) rescue '{}') : '{}'

unless File.exist?(PIN_FILE)
  File.write(PIN_FILE, "# The PIN for the phone remote. Change the number below, save, and it works at once.\n2026\n") rescue nil
end

def read_pin
  File.readlines(PIN_FILE).map(&:strip).find { |l| !l.empty? && !l.start_with?('#') } || '2026'
rescue StandardError
  '2026'
end

def save_settings(config)
  text = JSON.pretty_generate(config.sort.to_h)
  return if text == $saved_text
  $saved_text = text
  tmp = SETTINGS_FILE + '.tmp'
  File.write(tmp, text)
  File.rename(tmp, SETTINGS_FILE)
rescue StandardError
  nil
end

def run(*cmd)
  IO.popen(cmd, err: File::NULL, &:read).to_s.strip
rescue StandardError
  ''
end

def addresses
  urls = []
  add = lambda do |host|
    next if host.nil? || host.empty? || host.start_with?('127.') || host.start_with?('169.254.')
    url = "http://#{host}:#{PORT}/remote"
    urls << url unless urls.include?(url)
  end
  name = run('scutil', '--get', 'LocalHostName')
  add.call(name + '.local') unless name.empty?
  Socket.ip_address_list.each { |a| add.call(a.ip_address) if a.ipv4? && !a.ipv4_loopback? }
  urls
end

# whether the keeper that holds the wall open full screen is running
def wall_running
  Process.kill(0, File.read(WALL_PID).strip.to_i)
  true
rescue StandardError
  false
end

def close_wall_browser
  system('pkill', '-f', 'SightLines Wall', out: File::NULL, err: File::NULL)   # the wall's own Chrome
  safari = begin
    File.readlines(BROWSER_FILE).reject { |l| l.start_with?('#') }.any? { |l| l.strip.downcase == 'safari' }
  rescue StandardError
    true
  end
  system('osascript', '-e', 'tell application "Safari" to quit', out: File::NULL, err: File::NULL) if safari
end

def system_command(name)
  case name
  when 'wall_stop'
    File.write(STOP_FLAG, '')
    close_wall_browser
  when 'wall_start', 'wall_restart'
    File.delete(STOP_FLAG) if File.exist?(STOP_FLAG)
    if name == 'wall_restart'
      close_wall_browser   # the keeper opens it again within a few seconds
      sleep 1
    end
    unless wall_running
      pid = Process.spawn('/bin/bash', WALL_LOOP, chdir: ROOT, pgroup: true, out: File::NULL, err: File::NULL)
      Process.detach(pid)
    end
  when 'shutdown'
    Process.detach(Process.spawn('osascript', '-e', 'tell application "System Events" to shut down'))
  when 'restart_mac'
    Process.detach(Process.spawn('osascript', '-e', 'tell application "System Events" to restart'))
  end
rescue StandardError
  nil
end

def respond(c, status, type, body, head = false)
  c.write("HTTP/1.1 #{status}\r\nContent-Type: #{type}\r\nContent-Length: #{body.bytesize}\r\n" \
          "Cache-Control: no-store, max-age=0\r\nConnection: close\r\n\r\n")
  c.write(body) unless head
end

def json(c, obj, status = '200 OK')
  respond(c, status, 'application/json', JSON.generate(obj))
end

def query_param(target, key)
  q = target.to_s.split('?', 2)[1].to_s
  q.split('&').each do |kv|
    k, v = kv.split('=', 2)
    return v.to_s.gsub(/%([0-9A-Fa-f]{2})/) { $1.hex.chr } if k == key
  end
  ''
end

server = TCPServer.new('0.0.0.0', PORT)
trap('INT') { exit }
trap('TERM') { exit }

loop do
  client = server.accept
  Thread.new(client) do |c|
    begin
      request = c.gets.to_s
      headers = {}
      while (line = c.gets) && line != "\r\n"
        k, v = line.split(':', 2)
        headers[k.to_s.strip.downcase] = v.to_s.strip
      end
      method, target = request.split(' ')
      path = (target || '/').split('?').first
      path = path.gsub(/%([0-9A-Fa-f]{2})/) { $1.hex.chr }
      local = ['127.0.0.1', '::1', '::ffff:127.0.0.1'].include?(c.peeraddr[3])
      length = headers['content-length'].to_i
      body = length.positive? && length < 2_000_000 ? c.read(length).to_s : ''
      data = (JSON.parse(body) rescue {}) if method == 'POST'
      data = {} unless data.is_a?(Hash)

      if method == 'POST' && path == '/api/wall'
        if !local
          json(c, { 'error' => 'only the wall posts here' }, '403 Forbidden')
        else
          cmds = nil
          need = nil
          LOCK.synchronize do
            WALL['seen'] = Time.now.to_f
            WALL['state'] = data['state'] unless data['state'].nil?
            if data['config'].is_a?(Hash)
              WALL['config'] = data['config']
              save_settings(data['config'])
            end
            WALL['schema'] = data['schema'] unless data['schema'].nil?
            cmds = QUEUE.dup
            QUEUE.clear
            need = WALL['schema'].nil?
          end
          json(c, { 'cmds' => cmds, 'needSchema' => need })
        end
      elsif method == 'POST' && path == '/api/cmd'
        if data['pin'].to_s != read_pin
          json(c, { 'error' => 'wrong PIN' }, '403 Forbidden')
        else
          (data['cmds'].is_a?(Array) ? data['cmds'] : []).first(200).each do |cmd|
            next unless cmd.is_a?(Hash)
            if SYSTEM.include?(cmd['system'])
              Thread.new { system_command(cmd['system']) }
            else
              LOCK.synchronize do
                QUEUE.reject! { |q| q['set'] == cmd['set'] } if cmd.key?('set')
                QUEUE << cmd
                QUEUE.shift while QUEUE.size > 500
              end
            end
          end
          json(c, { 'ok' => true })
        end
      elsif method == 'POST'
        json(c, { 'error' => 'not found' }, '404 Not Found')
      elsif path == '/api/info'
        json(c, { 'urls' => addresses })
      elsif path == '/api/settings'
        if local
          respond(c, '200 OK', 'application/json', LOCK.synchronize { $saved_text })
        else
          json(c, { 'error' => 'only the wall reads this' }, '403 Forbidden')
        end
      elsif path == '/api/state'
        if query_param(target, 'pin') != read_pin
          json(c, { 'error' => 'wrong PIN' }, '403 Forbidden')
        else
          out = LOCK.synchronize do
            age = WALL['seen'] ? (Time.now.to_f - WALL['seen']) * 1000 : nil
            { 'ok' => true, 'age' => age, 'state' => WALL['state'], 'config' => WALL['config'], 'schema' => WALL['schema'],
              'running' => wall_running || (!age.nil? && age < 3000) }
          end
          json(c, out)
        end
      elsif path.start_with?('/api/')
        json(c, { 'error' => 'not found' }, '404 Not Found')
      elsif method != 'GET' && method != 'HEAD'
        respond(c, '405 Method Not Allowed', 'text/plain', '')
      else
        path = '/index.html' if path == '/'
        path = '/remote.html' if path == '/remote' || path == '/remote/'
        name = File.basename(path).downcase
        file = File.expand_path(File.join(ROOT, path))
        if %w[remote-pin.txt saved-settings.json saved-settings.json.tmp].include?(name) || name.start_with?('.') ||
           !file.start_with?(ROOT + File::SEPARATOR) || !File.file?(file)
          respond(c, '404 Not Found', 'text/plain', 'not found')
        else
          respond(c, '200 OK', TYPES.fetch(File.extname(file).downcase, 'application/octet-stream'), File.binread(file), method == 'HEAD')
        end
      end
    rescue StandardError
      # a closed connection is fine, keep serving
    ensure
      c.close rescue nil
    end
  end
end
