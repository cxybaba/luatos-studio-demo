"""Home PC bridge: local CLI for the chat agent, read-only HTTP for the screen."""
import argparse
import hmac
import ipaddress
import json
import os
import re
import sqlite3
import sys
from contextlib import closing
from datetime import date, datetime, time, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
import calendar_rules as cal

TZ = timezone(timedelta(hours=8))  # Home timezone: China Standard Time
MAX_NOTES = 48


def db(path):
    conn = sqlite3.connect(path, timeout=5)
    conn.row_factory = sqlite3.Row
    conn.executescript('''
        CREATE TABLE IF NOT EXISTS notes (
            id INTEGER PRIMARY KEY AUTOINCREMENT, day TEXT NOT NULL,
            kind TEXT NOT NULL, due INTEGER NOT NULL, text TEXT NOT NULL,
            done INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE IF NOT EXISTS arrival (day TEXT PRIMARY KEY, at INTEGER NOT NULL);
    ''')
    cal.setup(conn)
    return conn


def now_local():
    return datetime.now(TZ)


def save(conn, kind, day, clock, text, note_id=None):
    day = date.fromisoformat(day).isoformat()
    text = text.strip()
    if not 1 <= len(text) <= 40 or any(ord(c) < 32 or ord(c) == 127 for c in text):
        raise ValueError('事项须为 1–40 个字符，不含换行或控制字符')
    due = 0
    if kind == 'time':
        if not re.fullmatch(r'[0-9]{2}:[0-9]{2}', clock or ''):
            raise ValueError('定时事项需要 --time HH:MM')
        due = int(datetime.combine(date.fromisoformat(day), time.fromisoformat(clock), TZ).timestamp())
    elif kind != 'arrival' or clock is not None:
        raise ValueError('到家事项不使用 --time')
    conn.execute('BEGIN IMMEDIATE')
    with conn:
        if conn.execute('SELECT count(*) FROM notes WHERE day=? AND done=0 AND id!=?', (day, note_id or 0)).fetchone()[0] >= MAX_NOTES:
            raise ValueError(f'每天最多 {MAX_NOTES} 条未完成事项')
        if note_id is None:
            note_id = conn.execute('INSERT INTO notes(day,kind,due,text) VALUES(?,?,?,?)', (day, kind, due, text)).lastrowid
        elif not conn.execute('UPDATE notes SET day=?,kind=?,due=?,text=? WHERE id=? AND done=0',
                              (day, kind, due, text, note_id)).rowcount:
            raise ValueError('找不到该编号的未完成事项')
    return {'id': note_id, 'day': day, 'kind': kind, 'time': clock, 'text': text}


def arrival(conn, now):
    day, stamp = now.date().isoformat(), int(now.timestamp())
    with conn:
        conn.execute('INSERT OR IGNORE INTO arrival VALUES(?,?)', (day, stamp))
    return {'day': day, 'arrived': True}


def snapshot(conn, now):
    day, now_ts = now.date().isoformat(), int(now.timestamp())
    with conn:
        conn.execute('BEGIN')
        rows = conn.execute('SELECT id,kind,due,text FROM notes WHERE day=? AND done=0 ORDER BY due,id', (day,)).fetchall()
        arrived = conn.execute('SELECT at FROM arrival WHERE day=?', (day,)).fetchone()
    visible, pending_time, pending_arrival, next_at = [], 0, 0, ''
    for row in rows:
        if row['kind'] == 'arrival' and arrived is None:
            pending_arrival += 1
            continue
        stamp = arrived['at'] if row['kind'] == 'arrival' else row['due']
        clock = datetime.fromtimestamp(stamp, TZ).strftime('%H:%M')
        if stamp > now_ts:
            pending_time += 1
            next_at = next_at or clock
        else:
            visible.append(dict(id=row['id'], kind=row['kind'], at=clock, text=row['text']))
    return dict(day=day, clock=now.strftime('%H:%M'), items=visible, pending_time=pending_time,
                pending_arrival=pending_arrival, next_at=next_at, arrived=arrived is not None)


def serve(path, host, port, key):
    loopback = ipaddress.ip_address(host).is_loopback
    if not loopback and not re.fullmatch(r'[!-~]{24,128}', key):
        raise ValueError('监听局域网必须通过 MEMO_SCREEN_KEY 设置 24–128 位随机密钥')
    with closing(db(path)):
        pass

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass  # no note text, key, or peer address in logs

        def respond(self, code, obj):
            data = json.dumps(obj, ensure_ascii=False).encode('utf-8')
            self.send_response(code)
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Cache-Control', 'no-store')
            self.send_header('Content-Length', str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self):
            url = urlsplit(self.path)
            if url.path not in ('/v1/screen', '/v2/calendar'):
                return self.respond(404, {'error': 'not found'})
            given = self.headers.get('Authorization', '').encode('utf-8')
            if key and not hmac.compare_digest(given, ('Bearer ' + key).encode('utf-8')):
                return self.respond(401, {'error': 'unauthorized'})
            now = now_local()
            try:
                if url.path == '/v2/calendar':
                    month = cal.month(parse_qs(url.query, max_num_fields=5).get('month', [''])[0])
                with closing(db(path)) as conn:
                    payload = cal.feed(conn, month, now) if url.path == '/v2/calendar' else snapshot(conn, now)
            except ValueError:
                return self.respond(400, {'error': 'invalid month'})
            self.respond(200, payload)

    with ThreadingHTTPServer((host, port), Handler) as server:
        print(f'Screen feed: http://{host}:{server.server_port}/v1/screen', flush=True)
        server.serve_forever()


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--db', default=os.environ.get('MEMO_DB'), help='absolute path to local SQLite database')
    sub = p.add_subparsers(dest='command', required=True)
    s = sub.add_parser('serve')
    s.add_argument('--host', default='127.0.0.1')
    s.add_argument('--port', type=int, default=8765)
    for command in ('add', 'edit'):
        a = sub.add_parser(command)
        if command == 'edit':
            a.add_argument('id', type=int)
        a.add_argument('--kind', choices=('time', 'arrival'), required=True)
        a.add_argument('--day', required=True)
        a.add_argument('--time')
        a.add_argument('--text', required=True)
    l = sub.add_parser('list')
    l.add_argument('--day')
    for command in ('done', 'remove'):
        sub.add_parser(command).add_argument('id', type=int)
    sub.add_parser('arrived')
    sub.add_parser('today')
    for command in ('event-add', 'event-edit'):
        a = sub.add_parser(command)
        a.set_defaults(id=None)
        if command == 'event-edit':
            a.add_argument('id', type=int)
        a.add_argument('--day', required=True)
        a.add_argument('--time', required=True)
        a.add_argument('--text', required=True)
        a.add_argument('--end', dest='end_at', help='optional same-day end time HH:MM')
        a.add_argument('--category', choices=cal.GROUPS, default='life')
        a.add_argument('--repeat', choices=cal.FREQ, default='once')
        a.add_argument('--interval', type=int, default=1)
        a.add_argument('--weekdays')
        a.add_argument('--until')
    sub.add_parser('event-list').add_argument('--month')
    sub.add_parser('event-remove').add_argument('id', type=int)
    args = p.parse_args()
    try:
        now = now_local()
        if args.command == 'today':
            result = {'day': now.date().isoformat(), 'tomorrow': (now.date() + timedelta(days=1)).isoformat(),
                      'clock': now.strftime('%H:%M'), 'timezone': 'UTC+08:00'}
        else:
            if not args.db or not Path(args.db).is_absolute():
                raise ValueError('先将 MEMO_DB 或 --db 设为本机数据库绝对路径')
            path = Path(args.db)
            if args.command == 'serve':
                serve(path, args.host, args.port, os.environ.get('MEMO_SCREEN_KEY', ''))
                return 0
            with closing(db(path)) as conn:
                if args.command in ('add', 'edit'):
                    result = save(conn, args.kind, args.day, args.time, args.text, getattr(args, 'id', None))
                elif args.command == 'arrived':
                    result = arrival(conn, now)
                elif args.command in ('event-add', 'event-edit'):
                    result = cal.save(conn, args)
                elif args.command == 'event-list':
                    result = cal.feed(conn, cal.month(args.month or now.strftime('%Y-%m')), now)
                elif args.command == 'event-remove':
                    with conn:
                        if not conn.execute('DELETE FROM calendar_events WHERE id=?', (args.id,)).rowcount:
                            raise ValueError('找不到该日程编号')
                    result = {'id': args.id, 'status': args.command}
                elif args.command == 'list':
                    day = date.fromisoformat(args.day).isoformat() if args.day else now.date().isoformat()
                    result = [dict(row) for row in conn.execute('SELECT * FROM notes WHERE day=? ORDER BY id', (day,))]
                else:
                    with conn:
                        if args.command == 'done':
                            count = conn.execute('UPDATE notes SET done=1 WHERE id=?', (args.id,)).rowcount
                        else:
                            count = conn.execute('DELETE FROM notes WHERE id=?', (args.id,)).rowcount
                        if not count:
                            raise ValueError('找不到该编号')
                    result = {'id': args.id, 'status': args.command}
        print(json.dumps(result, ensure_ascii=False))
        return 0
    except (ValueError, OSError, sqlite3.Error) as exc:
        print(json.dumps({'error': str(exc)}, ensure_ascii=False), file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        return 0


if __name__ == '__main__':
    os.umask(0o077)  # newly created databases contain private reminders
    sys.exit(main())
