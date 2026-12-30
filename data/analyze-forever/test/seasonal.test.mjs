import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { SEASON_IDS, SEASONS, seasonOn } from '../src/seasonal/calendar.ts';

const at = (date, region = 'HU') => seasonOn(new Date(`${date}T12:00Z`), { ...SEASONS, region });

test('every occasion has a strip and a line in the docs', () => {
  const css = readFileSync(new URL('../src/seasonal/accents.css', import.meta.url), 'utf8');
  const docs = readFileSync(new URL('../docs/seasonal.md', import.meta.url), 'utf8');
  assert.equal(new Set(SEASON_IDS).size, 17);
  assert.deepEqual([...css.matchAll(/data-seasonal-theme="([a-z0-9-]+)"/g)].map((m) => m[1]).sort(), [...SEASON_IDS].sort());
  assert.deepEqual([...docs.matchAll(/^\| `([a-z0-9-]+)`/gm)].map((m) => m[1]).sort(), [...SEASON_IDS].sort());
});

test('every look has a picture of its own for the button', () => {
  const art = ['autumn', 'christmas', 'spring', 'summer', 'winter'].map((file) => readFileSync(new URL(`../src/seasonal/${file}.tsx`, import.meta.url), 'utf8')).join('');
  const icons = [...art.matchAll(/\bIcon: (\w+)/g)].map((m) => m[1]);
  assert.equal(icons.length, SEASON_IDS.length);
  assert.equal(new Set(icons).size, icons.length);
});

test('a day starts and ends at midnight in Budapest, wherever the visitor is', () => {
  const on = (time) => seasonOn(new Date(time));
  assert.equal(on('2026-08-19T21:59:59Z'), undefined);
  assert.equal(on('2026-08-19T22:00:00Z'), 'hungary-august-20');
  assert.equal(on('2026-08-20T22:00:00Z'), undefined);
  assert.equal(on('2026-11-30T22:59:59Z'), undefined);
  assert.equal(on('2026-11-30T23:00:00Z'), 'christmas');
});

test("Hungary's year", () => {
  for (const [date, expected] of [
    ['2026-11-30', undefined], ['2026-12-01', 'christmas'], ['2026-12-24', 'christmas'], ['2026-12-30', 'christmas'], ['2026-12-31', 'new-year'], ['2027-01-01', 'new-year'], ['2027-01-02', undefined],
    ['2027-02-14', 'valentines'], ['2027-03-17', 'st-patricks'], ['2027-03-26', undefined], ['2027-03-27', 'easter'], ['2027-03-29', 'easter'], ['2027-03-30', undefined],
    ['2027-04-01', 'april-fools'], ['2027-05-01', 'may-day'], ['2027-05-02', 'mothers-day'], ['2027-05-09', undefined], ['2027-08-20', 'hungary-august-20'],
    ['2027-09-01', 'back-to-school'], ['2027-09-08', undefined], ['2027-10-31', 'halloween'], ['2027-11-25', undefined],
  ]) assert.equal(at(date), expected, date);
});

test('looks of other countries', () => {
  for (const [date, region, expected] of [
    ['2027-06-25', 'SE', 'midsummer'], ['2027-06-27', 'SE', undefined], ['2027-02-06', 'HK', 'lunar-new-year'], ['2027-02-09', 'HK', undefined],
    ['2026-02-18', 'SA', 'ramadan'], ['2026-03-20', 'SA', 'eid-al-fitr'], ['2027-03-10', 'SA', undefined], ['2027-10-03', 'DE', 'oktoberfest'], ['2027-10-04', 'DE', undefined],
    ['2027-11-25', 'US', 'thanksgiving'], ['2027-10-11', 'CA', 'thanksgiving'], ['2027-09-06', 'US', 'may-day'], ['2027-03-07', 'GB', 'mothers-day'], ['2027-05-09', 'US', 'mothers-day'],
  ]) assert.equal(at(date, region), expected, `${date} ${region}`);
});

test('it can be turned off', () => {
  assert.equal(seasonOn(new Date('2026-12-24T12:00Z'), { ...SEASONS, enabled: false }), undefined);
});
