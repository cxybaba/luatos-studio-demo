import unittest
from argparse import Namespace
from datetime import datetime

import bridge
import calendar_rules as cal


class CalendarRules(unittest.TestCase):
    def setUp(self):
        self.conn = bridge.db(':memory:')
        self.addCleanup(self.conn.close)

    def create(self, **overrides):
        args = dict(id=None, day='2026-12-01', time='18:40', text='游泳练习', category='learn',
                    repeat='once', interval=1, weekdays=None, until=None)
        args.update(overrides)
        return cal.save(self.conn, Namespace(**args))

    def days(self, month, note_id):
        now = datetime(2026,12,1,8,tzinfo=bridge.TZ)
        return [day for day, rows in cal.feed(self.conn, cal.month(month), now)['days'].items()
                if any(item['id']==note_id for item in rows)]

    def test_custom_weekdays_with_two_week_interval_and_end(self):
        e=self.create(repeat='weekly', interval=2, weekdays='2,4', until='2026-12-17')
        self.assertEqual(self.days('2026-12', e['id']), ['2026-12-01','2026-12-03','2026-12-15','2026-12-17'])
        self.assertEqual(self.days('2027-01', e['id']), [])

    def test_daily_cross_year(self):
        e=self.create(day='2026-12-30', repeat='daily', interval=2, until='2027-01-03')
        self.assertEqual(self.days('2027-01', e['id']), ['2027-01-01','2027-01-03'])

    def test_monthly_31_skips_short_months(self):
        e=self.create(day='2026-12-31', repeat='monthly')
        self.assertEqual(self.days('2027-02', e['id']), [])
        self.assertEqual(self.days('2027-03', e['id']), ['2027-03-31'])

    def test_first_friday(self):
        e=self.create(day='2026-12-04', repeat='month-weekday')
        self.assertEqual(self.days('2027-01', e['id']), ['2027-01-01'])

    def test_leap_day_anniversary(self):
        e=self.create(day='2028-02-29', repeat='yearly')
        self.assertEqual(self.days('2029-02', e['id']), [])
        self.assertEqual(self.days('2032-02', e['id']), ['2032-02-29'])

    def test_edit_keeps_id_and_replaces_occurrences(self):
        e=self.create()
        self.create(id=e['id'], day='2026-12-02')
        self.assertEqual(self.days('2026-12', e['id']), ['2026-12-02'])

    def test_legacy_reminder_still_has_its_trigger(self):
        e=bridge.save(self.conn,'arrival','2026-12-01',None,'准备早餐食材')
        now=datetime(2026,12,1,19,0,tzinfo=bridge.TZ)
        self.assertEqual(bridge.snapshot(self.conn,now)['pending_arrival'],1)
        self.assertEqual(self.days('2026-12',-e['id']),['2026-12-01'])
        bridge.arrival(self.conn,now)
        self.assertEqual(bridge.snapshot(self.conn,now)['items'][0]['at'],'19:00')

    def test_end_time_kept_in_repeat_instances(self):
        event = self.create(end_at='19:20', repeat='daily')
        now = datetime(2026,12,1,8,tzinfo=bridge.TZ)
        rows = cal.feed(self.conn, cal.month('2026-12'), now)['days']['2026-12-02']
        self.assertEqual((rows[0]['id'], rows[0]['at'], rows[0]['end_at']), (event['id'], '18:40', '19:20'))
        for end_at in ('18:40', '18:30', '24:00'):
            with self.subTest(end_at=end_at),self.assertRaises(ValueError):
                self.create(end_at=end_at)

    def test_upgrade_original_database_without_end_time(self):
        self.conn.executescript('''
            DROP TABLE calendar_events;
            CREATE TABLE calendar_events (id INTEGER PRIMARY KEY, day TEXT, at TEXT, text TEXT,
                category TEXT, frequency TEXT, step INTEGER, weekdays TEXT, until_day TEXT);
            INSERT INTO calendar_events VALUES(1,'2026-12-01','09:30','借书','learn','once',1,'','');
        ''')
        cal.setup(self.conn)
        cal.setup(self.conn)
        self.assertEqual(self.conn.execute('SELECT at,end_at FROM calendar_events').fetchone()[:], ('09:30',''))

    def test_reject_bad_rules(self):
        for args in ({'repeat':'daily','weekdays':'1'}, {'interval':0}, {'repeat':'weekly','weekdays':'8'}, {'until':'2026-11-30'}, {'time':'25:00'}):
            with self.subTest(args=args),self.assertRaises(ValueError):
                self.create(**args)


if __name__ == '__main__':
    unittest.main()
