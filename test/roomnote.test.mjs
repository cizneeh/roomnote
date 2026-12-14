import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { test } from 'node:test'
import { active, bounds, findSpot, inspect, make, sample, valid } from '../public/model.mjs'

test('sample, clearance and rotation use centimetres', () => {
  const s = sample(),
    p = active(s)
  assert.equal(valid(s), true)
  for (const f of p.items) assert.deepEqual(inspect(s.house, p, f).issues, [])
  const piano = make('piano', 40, 100, 270)
  assert.deepEqual(bounds(piano), { x: 22.5, y: 35, w: 35, d: 130 })
  const desk = p.items[0]
  assert.equal(inspect(s.house, p, desk).values[1], 8)
  const other = make('chair', desk.x, desk.y)
  assert.ok(inspect(s.house, p, other).issues.includes(desk.name))
  findSpot(s.house, p, other, desk.x, desk.y)
  assert.deepEqual(inspect(s.house, p, other).issues, [])
  desk.rot = 47
  assert.equal(valid(s), false)
})
test('door swing, sliding partitions and edge contact', () => {
  const s = sample(),
    p = active(s)
  const f = make('stool', 120, 388)
  assert.ok(inspect(s.house, p, f).caution.length > 0)
  const part = { kind: 'slider', x: 30, y: 215, w: 210, d: 10 }
  s.house.walls.push(part)
  f.x = 180
  f.y = 224
  assert.deepEqual(inspect(s.house, p, f).issues, [])
  p.open = false
  assert.ok(inspect(s.house, p, f).issues.length > 0)
  f.y = 244
  assert.deepEqual(inspect(s.house, p, f).issues, [])
})
test('local API saves atomically, rejects stale revisions and keeps captures independent', async (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'roomnote-'))
  const server = spawn(process.execPath, ['server.mjs'], {
    env: { ...process.env, ROOMNOTE_DATA: dir, PORT: '0' },
  })
  t.after(async () => {
    if (server.exitCode === null) {
      server.kill()
      await once(server, 'exit')
    }
    rmSync(dir, { recursive: true, force: true })
  })
  const [message] = await once(server.stdout, 'data', { signal: AbortSignal.timeout(5000) })
  const root = message.toString().trim().split(' ').pop()
  const get = async (route) => (await fetch(`${root}/api/${route}`)).json()
  const post = (route, body) =>
    fetch(`${root}/api/${route}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    })
  const s = await get('state')
  const id = active(s).items[0].id
  const initialX = active(s).items[0].x
  const move = { op: 'set', id, props: { x: initialX + 15 } }
  const request = { revision: s.revision, actions: [{ op: 'copy', name: '試作' }, move] }
  assert.equal((await post('actions', request)).status, 200)
  assert.equal((await post('actions', request)).status, 409)
  const next = await get('state')
  assert.equal(next.plans[0].items[0].x, initialX)
  assert.equal(active(next).items[0].x, initialX + 15)
  assert.ok(existsSync(join(dir, 'backup', '1.json')))
  assert.equal(
    (
      await post('actions', {
        revision: next.revision,
        actions: [move, { op: 'set', id, props: { d: -2 } }],
      })
    ).status,
    400,
  )
  assert.deepEqual(await get('state'), next)
  assert.equal((await fetch(`${root}/data/room.json`)).status, 404)
  assert.equal(
    (await fetch(`${root}/api/state`, { headers: { Origin: 'http://other.invalid' } })).status,
    403,
  )
  const jpeg = `data:image/jpeg;base64,${Buffer.concat([Buffer.from([255, 216]), Buffer.alloc(555), Buffer.from([255, 217])]).toString('base64')}`
  assert.equal((await post('views', { revision: s.revision, jpeg })).status, 409)
  assert.equal((await post('views', { revision: next.revision, jpeg })).status, 200)
  const capture = await get('views/latest')
  assert.equal(
    (await post('actions', { revision: next.revision, actions: [{ op: 'remove', id }] })).status,
    200,
  )
  const snapshot = JSON.parse(readFileSync(join(dir, 'views', `${capture.id}.json`), 'utf8'))
  assert.deepEqual(snapshot.plan, active(next))
  assert.equal((await get('inspect')).length, active(next).items.length - 1)
})
