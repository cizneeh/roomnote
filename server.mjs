import { randomUUID } from 'node:crypto'
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  renameSync,
  unlinkSync,
  writeFileSync,
} from 'node:fs'
import { createServer } from 'node:http'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { active, catalog, inspect, make, sample, valid } from './public/model.mjs'

const base = dirname(fileURLToPath(import.meta.url))
const dir = resolve(process.env.ROOMNOTE_DATA || join(base, 'data'))
const port = Number(process.env.PORT || 4327)
const origin = `http://127.0.0.1:${port}`
const db = join(dir, 'room.json')
const initial = join(dir, 'initial.json')
const views = join(dir, 'views')
const backups = join(dir, 'backup')
for (const d of [dir, views, backups]) mkdirSync(d, { recursive: true, mode: 0o700 })
function save(path, s) {
  const tmp = `${path}.tmp`
  writeFileSync(tmp, JSON.stringify(s, null, 2), { mode: 0o600 })
  renameSync(tmp, path)
}
function read(path) {
  return JSON.parse(readFileSync(path, 'utf8'))
}
if (!existsSync(initial)) save(initial, sample())
if (!existsSync(db)) copyFileSync(initial, db)
const seed = read(initial)
let current = read(db)
if (!valid(seed) || !valid(current)) throw Error('初期データ・保存データの形式をご確認ください')
function error(message, status = 400) {
  throw Object.assign(new Error(message), { status })
}
function change(input) {
  if (input.revision !== current.revision) error('別の画面で保存されました', 409)
  const next = {
    ...current,
    plans: input.plans,
    active: input.active,
    revision: current.revision + 1,
  }
  if (!valid(next) || Buffer.byteLength(JSON.stringify(next)) > 2_500_000)
    error('寸法・名前・件数をご確認ください')
  copyFileSync(db, join(backups, `${String(current.revision)}.json`))
  const nums = readdirSync(backups)
    .filter((n) => /^\d+\.json$/.test(n))
    .sort((a, b) => parseInt(b, 10) - parseInt(a, 10))
  for (const name of nums.slice(50)) unlinkSync(join(backups, name))
  save(db, next)
  current = next
  return { revision: next.revision }
}
function update({ revision, planId, actions }) {
  const state = structuredClone(current)
  let plan = state.plans.find((p) => p.id === (planId ?? state.active))
  if (!plan || !Array.isArray(actions) || !actions.length) error('プランと操作を指定してください')
  if (actions.length > 500) error('一度の操作が多すぎます')
  for (const a of actions) {
    if (
      a.props &&
      !Object.keys(a.props).every((key) =>
        (a.op === 'camera'
          ? ['x', 'y', 'angle', 'fov', 'tilt', 'eye']
          : ['x', 'y', 'w', 'd', 'h', 'rot', 'color', 'name']
        ).includes(key),
      )
    )
      error('変更できない項目です')
    const f = plan.items.find((i) => i.id === a.id)
    if (a.op === 'set' && f) Object.assign(f, a.props, { id: a.id })
    else if (a.op === 'add')
      plan.items.push({ ...make(a.kind, a.x, a.y), ...a.props, id: randomUUID() })
    else if (a.op === 'remove' && f) plan.items.splice(plan.items.indexOf(f), 1)
    else if (a.op === 'camera') Object.assign(plan.camera, a.props)
    else if (a.op === 'door') plan.open = a.open
    else if (a.op === 'activate') state.active = plan.id
    else if (a.op === 'copy') {
      if (state.plans.length >= 100) error('レイアウトは100案までです')
      const copy = { ...structuredClone(plan), name: a.name, id: randomUUID() }
      state.plans.push(copy)
      state.active = copy.id
      plan = copy
    } else error('操作または家具IDを確認してください')
  }
  return change({ ...state, revision })
}
function shoot({ revision, jpeg }) {
  if (revision !== current.revision) error('変更を保存してからもう一度お試しください', 409)
  if (typeof jpeg !== 'string' || !jpeg.startsWith('data:image/jpeg;base64,'))
    error('画像がありません')
  const buf = Buffer.from(jpeg.split(',')[1], 'base64')
  if (buf[0] !== 255 || buf[1] !== 216 || buf.length < 500) error('JPEGの保存に失敗しました')
  const id = new Date().toISOString().replace(/[:.]/g, '-')
  const plan = active(current)
  const file = {
    id,
    revision,
    house: current.house,
    plan,
    unit: 'cm',
    coordinates: '上から見て右が+x、下が+y。カメラは上が0度、時計回り。画角は水平。',
    request:
      '同名のJPEGを構図の基準に、寸法・配置・開口とカメラの向きを保った自然な室内写真にしてください。',
  }
  writeFileSync(join(views, `${id}.jpg`), buf, { mode: 0o600 })
  save(join(views, `${id}.json`), file)
  save(join(views, 'latest.json'), { id, plan: plan.name })
  return { id }
}
const files = {
  '/': 'index.html',
  '/app.js': 'app.js',
  '/app.css': 'app.css',
  '/favicon.svg': 'favicon.svg',
}
const types = { html: 'text/html', css: 'text/css', js: 'text/javascript', svg: 'image/svg+xml' }
const server = createServer(async (req, res) => {
  const json = (body, status = 200) => {
    res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' })
    res.end(JSON.stringify(body))
  }
  res.setHeader('Cache-Control', 'no-store')
  res.setHeader('X-Content-Type-Options', 'nosniff')
  res.setHeader(
    'Content-Security-Policy',
    "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; frame-ancestors 'none'; base-uri 'none'",
  )
  try {
    const boundPort = server.address().port
    if (
      ![`127.0.0.1:${boundPort}`, `localhost:${boundPort}`].includes(req.headers.host) ||
      (req.headers.origin && req.headers.origin !== `http://${req.headers.host}`) ||
      (req.headers['sec-fetch-site'] === 'cross-site' && req.url.startsWith('/api/'))
    )
      error('この端末から開いてください', 403)
    const path = new URL(req.url, origin).pathname
    if (req.method === 'GET') {
      if (Object.hasOwn(files, path)) {
        const name = files[path]
        const body = readFileSync(join(base, 'public', name))
        res.writeHead(200, { 'Content-Type': `${types[name.split('.').pop()]}; charset=utf-8` })
        res.end(body)
        return
      }
      if (path === '/api/state') return json(current)
      if (path === '/api/version') return json({ revision: current.revision })
      if (path === '/api/catalog') return json(catalog)
      if (path === '/api/initial') return json(seed)
      if (path === '/api/inspect')
        return json(
          active(current).items.map((f) => ({
            id: f.id,
            name: f.name,
            ...inspect(current.house, active(current), f),
          })),
        )
      if (path === '/api/views/latest')
        return json(existsSync(join(views, 'latest.json')) ? read(join(views, 'latest.json')) : {})
      if (/^\/api\/views\/[0-9TZ-]+\.jpg$/.test(path)) {
        const buf = readFileSync(join(views, path.split('/').pop()))
        res.writeHead(200, { 'Content-Type': 'image/jpeg' })
        res.end(buf)
        return
      }
    }
    if (req.method === 'POST' || req.method === 'PUT') {
      if (req.headers['content-type']?.split(';')[0] !== 'application/json')
        error('JSONのみ受け付けます', 415)
      let size = 0
      const raw = []
      for await (const part of req) {
        size += part.length
        if (size > 5_000_000) error('容量が大きすぎます', 413)
        raw.push(part)
      }
      const input = JSON.parse(Buffer.concat(raw).toString('utf8'), (key, value) => {
        if (key === '__proto__' || key === 'constructor' || key === 'prototype')
          error('使用できないキーです')
        return value
      })
      if (path === '/api/state' && req.method === 'PUT') return json(change(input))
      if (path === '/api/actions' && req.method === 'POST') return json(update(input))
      if (path === '/api/views' && req.method === 'POST') return json(shoot(input))
    }
    error('見つかりません', 404)
  } catch (e) {
    json({ error: e.status ? e.message : 'データの読み書きに失敗しました' }, e.status || 400)
  }
})
server.listen(port, '127.0.0.1', () =>
  console.log(`Roomnote  http://127.0.0.1:${server.address().port}`),
)
