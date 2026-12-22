#!/usr/bin/env python3
"""Run original scenes with real Metal + Runtime MCP but no macOS window.

Only intended for local QA with the validated macOS Godot 4.8 build. The native
Godot embedded-debug socket is private and strictly receive-only. The separate
standard Runtime MCP endpoint stays authenticated and pinned to localhost. No
editor, app bundle, project or real profile settings are changed.
"""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import plistlib
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time


WATCH_SOURCE = '''import AppKit
import CoreGraphics
import Foundation

let directory = CommandLine.arguments[1]
let limit = Double(CommandLine.arguments[2]) ?? 10
func ms() -> Int64 { Int64(ProcessInfo.processInfo.systemUptime * 1000) }
func log(_ s: String) { print("\\(ms()) \\(s)"); fflush(stdout) }
let ws = NSWorkspace.shared
let start = ms()
let baseline = ws.frontmostApplication?.processIdentifier ?? 0
let nc = ws.notificationCenter
var target: pid_t = 0
var activated = Set<pid_t>()
let obs = nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
    object: nil, queue: .main) { n in
    if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
        activated.insert(app.processIdentifier)
    }
}
func windows() -> [[String:Any]]? {
    CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],
        kCGNullWindowID) as? [[String:Any]]
}
// Fail before launch if the OS user/session cannot observe the foreground.
if baseline == 0 || windows()?.isEmpty != false {
    log("UNAVAILABLE foreground or Quartz window owner metadata")
    exit(20)
}
log("BEFORE foreground=\\(baseline)")
try Data("ready".utf8).write(to: URL(fileURLWithPath: directory+"/watch.ready"), options: .atomic)
var nextWindow = 0 as Int64
var nextNote = 0 as Int64
var focusSamples = 0
var windowSamples = 0
var targetFocus = 0
var targetWindows = 0
var event = false
var observedWindows = false
var cursorMovedSamples = 0
var mouseProbeSamples = 0
var mouseProbeMovedSamples = 0
var priorPointer = NSEvent.mouseLocation
var after = Int64.max
while Double(ms()-start)/1000 < limit && ms() < after {
    if target == 0, let raw = try? String(contentsOfFile: directory+"/game.pid", encoding:.utf8),
        let pid = Int32(raw.trimmingCharacters(in:.whitespacesAndNewlines)) {
        target = pid
        log("TARGET pid=\\(pid)")
    }
    if target != 0 {
        focusSamples += 1
        let pointer = NSEvent.mouseLocation
        let moved = hypot(pointer.x-priorPointer.x,pointer.y-priorPointer.y) > 0.4
        priorPointer = pointer
        if moved { cursorMovedSamples += 1 }
        if FileManager.default.fileExists(atPath: directory+"/mouse-probe.begin") &&
            !FileManager.default.fileExists(atPath: directory+"/mouse-probe.end") {
            mouseProbeSamples += 1
            if moved { mouseProbeMovedSamples += 1 }
        }
        let fg = ws.frontmostApplication?.processIdentifier ?? 0
        if fg == target { targetFocus += 1 }
        event = activated.contains(target)
        if ms() >= nextWindow, let visible = windows() {
            nextWindow = ms()+26
            observedWindows = observedWindows || !visible.isEmpty
            windowSamples += 1
            if visible.contains(where:{ ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == target }) {
                targetWindows += 1
            }
        }
        if event || targetFocus > 0 || targetWindows > 0 {
            log("FAIL test application seen in real macOS foreground or window list")
            try? Data("stop".utf8).write(to: URL(fileURLWithPath:directory+"/watch.fail"), options:.atomic)
            break
        }
        if ms() >= nextNote {
            nextNote = ms()+7500
            log("SAMPLE foreground=\\(fg) polls=\\(focusSamples) windows=\\(windowSamples)")
        }
    }
    if after == Int64.max && FileManager.default.fileExists(atPath: directory+"/game.done") {
        after = ms()+390
    }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.012))
}
nc.removeObserver(obs)
let foreground = ws.frontmostApplication?.processIdentifier ?? 0
log("CURSOR positionPolls=\\(focusSamples) movedSamples=\\(cursorMovedSamples) deliberateInputSamples=\\(mouseProbeSamples) deliberateInputMoved=\\(mouseProbeMovedSamples)")
log("AFTER foreground=\\(foreground) focusPolls=\\(focusSamples) windowPolls=\\(windowSamples) targetFocus=\\(targetFocus) visibleTarget=\\(targetWindows) targetActivated=\\(event) windowListAvailable=\\(observedWindows)")
exit(target != 0 && focusSamples >= 22 && windowSamples >= 8 && observedWindows && !event && targetFocus == 0 && targetWindows == 0 ? 0 : 21)
'''


BUNDLE = Path('/Applications/Godot.app')
GODOT = BUNDLE / 'Contents/MacOS/Godot'
TESTED_GODOT_SHA256 = 'c10b61184966c27232258c8d9a803a73d1baa311c246a1b31c540393f822c64b'


def stop(child):
    if child is not None and child.poll() is None:
        child.terminate()
        try:
            child.wait(timeout=3)
        except subprocess.TimeoutExpired:
            child.kill()
            child.wait()


def marker(path, value):
    tmp = path.with_suffix(path.suffix + '.new')
    tmp.write_text(f'{value}\n')
    tmp.replace(path)


def select_port(port):
    # The toolkit itself uses bind-exact-or-fail. Never silently try a global
    # known port after a collision; start another private run instead.
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', port))
        return probe.getsockname()[1]


def passive_sink(listener, stats):
    try:
        with listener.accept()[0] as connection:
            stats['connected'] = True
            previous = b''
            while data := connection.recv(65536):
                stats['bytes'] += len(data)
                stream = previous + data
                for key, tag in (('context_seen', b'game_view:set_context_id'),
                                 ('mouse_mode_seen', b'game_view:mouse_set_mode'),
                                 ('mouse_warp_seen', b'game_view:warp_mouse')):
                    stats[key] = stats[key] or tag in stream
                previous = stream[-31:]
    except OSError:
        pass  # Child shutdown closes the native debugger channel.


def run(opts):
    project = Path(opts.project).expanduser().resolve(strict=True)
    if not (project / 'project.godot').is_file():
        raise ValueError('--project must be an existing Godot project folder')
    bundle = plistlib.loads((BUNDLE / 'Contents/Info.plist').read_bytes())
    if bundle.get('CFBundleShortVersionString') != '4.8' or bundle.get('CFBundleIdentifier') != 'org.godotengine.godot':
        raise ValueError('Installed Godot bundle is not the validated 4.8; recheck using a small fixture before using it')
    if not GODOT.is_file() or not os.access(GODOT, os.X_OK):
        raise ValueError('The validated Godot executable is unavailable')
    digest = hashlib.sha256()
    with GODOT.open('rb') as executable:
        while block := executable.read(1024 * 1024):
            digest.update(block)
    if digest.hexdigest() != TESTED_GODOT_SHA256:
        raise ValueError('The Godot binary changed; repeat the fixture before allowing a new binary to launch')
    output = Path(opts.output).expanduser().resolve()
    if output == project or output.is_relative_to(project):
        raise ValueError('--output must be a new directory outside the project')
    # All artifacts, including the Runtime MCP token, are private to this run.
    old_umask = os.umask(0o077)
    try:
        output.mkdir(mode=0o700, parents=True, exist_ok=False)
        home = output / 'home'
        (home / 'Library' / 'Application Support').mkdir(parents=True)
        port = select_port(opts.port)
        source = output / 'focus_watch.swift'
        source.write_text(WATCH_SOURCE)
        binary = output / 'focus_watch'
        subprocess.run(['/usr/bin/xcrun', 'swiftc', '-o', str(binary), str(source)], check=True, timeout=40)
        stats = {'connected': False, 'bytes': 0, 'context_seen': False, 'mouse_mode_seen': False, 'mouse_warp_seen': False}
        with (output / 'focus.log').open('wb') as focus_log, (output / 'console.log').open('wb') as console, \
                tempfile.TemporaryDirectory(dir='/tmp', prefix='xm-gpu-') as debug_dir, socket.socket(socket.AF_UNIX) as debug:
            endpoint = str(Path(debug_dir) / 'debug.sock')
            debug.bind(endpoint)
            debug.listen(1)
            debug.settimeout(opts.timeout + 3)
            drain = threading.Thread(target=passive_sink, args=(debug,stats), daemon=True)
            drain.start()
            watcher = subprocess.Popen([str(binary), str(output), str(opts.timeout + 5)],
                                       stdin=subprocess.DEVNULL, stdout=focus_log, stderr=subprocess.STDOUT)
            game = None
            failure = ''
            try:
                ready_by = time.monotonic() + 3
                while not (output / 'watch.ready').exists():
                    if watcher.poll() is not None or time.monotonic() >= ready_by:
                        raise RuntimeError('Could not verify user-session window metadata; Godot was not launched')
                    time.sleep(.014)
                env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home),
                           GODOT_MCP_RUNTIME='1', GODOT_MCP_RUNTIME_PORT=str(port), GODOT_QA_OUTPUT=str(output))
                command = [str(GODOT), '--embedded', '--wid', '1', '--editor-pid', str(os.getpid()),
                           '--remote-debug', 'unix://' + endpoint, '--skip-breakpoints', '--ignore-error-breaks',
                           '--path', str(project), '--rendering-driver', 'metal', '--rendering-method', 'forward_plus',
                           '--audio-driver', opts.audio_driver, '--resolution', opts.resolution, '--max-fps', str(opts.fps),
                           '--log-file', str(output / 'engine.log')]
                if opts.quit_after:
                    command.extend(('--quit-after', str(opts.quit_after)))
                if opts.script:
                    command.extend(('--script', str(Path(opts.script).expanduser().resolve(strict=True))))
                if opts.scene:
                    command.append(opts.scene)
                if opts.game_args:
                    command.extend(['--', *opts.game_args])
                game = subprocess.Popen(command, env=env, cwd=project, stdin=subprocess.DEVNULL,
                                        stdout=console, stderr=subprocess.STDOUT)
                marker(output / 'game.pid', game.pid)
                marker(output / 'runtime.port', port)
                print(f'Embedded PID {game.pid}; isolated Runtime MCP 127.0.0.1:{port}; logs {output}', flush=True)
                deadline = time.monotonic() + opts.timeout
                while game.poll() is None:
                    if (output / 'watch.fail').exists() or watcher.poll() is not None:
                        failure = 'macOS observer detected a window/focus change or stopped before the game'
                        break
                    if time.monotonic() >= deadline:
                        failure = 'game reached the test deadline'
                        break
                    time.sleep(.025)
            except KeyboardInterrupt:
                failure = 'interrupted by operator'
            finally:
                stop(game)
                marker(output / 'game.done', game.returncode if game is not None else 'not-started')
                try:
                    watcher.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    stop(watcher)
            if stats['connected']:
                drain.join(timeout=.4)
            summary = {'game_exit': game.returncode if game else None, 'foreground_exit': watcher.returncode,
                       'runtime_port': port, 'passive_debugger': stats, 'launcher_failure': failure}
            (output / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
            print(json.dumps(summary, ensure_ascii=False), flush=True)
            return 0 if game is not None and game.returncode == 0 and watcher.returncode == 0 and stats['context_seen'] and not failure else 1
    finally:
        os.umask(old_umask)


def main():
    if sys.platform != 'darwin':
        raise SystemExit('This launcher is specifically for macOS with Godot 4.8 embedded Metal.')
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--project', default=str(Path(__file__).resolve().parents[1]))
    cli.add_argument('--output', required=True, help='new private artifact and isolated HOME directory outside the project')
    cli.add_argument('--script', help='optional external SceneTree smoke script')
    cli.add_argument('--scene', help='optional original res:// scene (without --script)')
    cli.add_argument('--arg', action='append', default=[], dest='game_args', help='one user argument (repeatable)')
    cli.add_argument('--resolution', default='960x540')
    cli.add_argument('--fps', type=int, default=30, choices=(24,30,60))
    cli.add_argument('--port', type=int, default=0, help='0 picks a free loopback port; read output/runtime.port')
    cli.add_argument('--timeout', type=float, default=120)
    cli.add_argument('--audio-driver', choices=('Dummy','CoreAudio'), default='Dummy',
                     help='CoreAudio only with an isolated external capture script that mutes its own output')
    cli.add_argument('--quit-after', type=int, default=0, help='optional automatic normal exit after N engine iterations')
    opts = cli.parse_args()
    if (opts.script and opts.scene) or (opts.scene and not opts.scene.startswith('res://')):
        cli.error('use either --script OR one original --scene res://…')
    if opts.audio_driver == 'CoreAudio' and not opts.script:
        cli.error('CoreAudio is reserved for an explicit external --script that mutes only its Godot Master output')
    try:
        width, height = map(int, opts.resolution.split('x'))
        assert 128 <= width <= 2560 and 128 <= height <= 1600
    except (ValueError, AssertionError):
        cli.error('--resolution must look like 960x540 and remain within the QA frame budget')
    if not 5 <= opts.timeout <= 1500 or not 0 <= opts.quit_after or not 0 <= opts.port <= 65535:
        cli.error('timeout must be 5–1500s, quit-after nonnegative, and port 0–65535')
    def interrupt(_sig, _frame):
        raise KeyboardInterrupt
    signal.signal(signal.SIGTERM, interrupt)
    signal.signal(signal.SIGHUP, interrupt)
    try:
        path = f'/tmp/xmaschurch-metal-qa-{os.getuid()}.lock'
        with os.fdopen(os.open(path, os.O_CREAT|os.O_RDWR|os.O_NOFOLLOW|os.O_CLOEXEC, 0o600), 'w+') as lock:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX|fcntl.LOCK_NB)
            except BlockingIOError:
                cli.exit(3, 'Another validated embedded QA run is active; do not start a parallel GPU run.\n')
            return run(opts)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        cli.exit(2, f'No verified launch: {error}\n')
    return 1


if __name__ == '__main__':
    sys.exit(main())
