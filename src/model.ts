export type Box = { x: number; y: number; w: number; d: number }
export type Piece = Box & {
  id: string
  kind: string
  name: string
  rot: number
  h: number
  color: string
}
export type View = { x: number; y: number; angle: number; eye: number; tilt: number; fov: number }
export type Plan = {
  id: string
  name: string
  items: Piece[]
  open: boolean
  camera: View
  views: (View & { name: string })[]
}
export type Block = Box & { kind: string; h?: number }
export type House = {
  width: number
  depth: number
  walls: Block[]
  floors: Block[]
  doors: number[][]
  labels: [number, number, string, string?][]
  notes: string[]
}
export type State = { revision: number; active: string; house: House; plans: Plan[] }
export const palette = [
  '#dfb57f',
  '#ac7854',
  '#819d86',
  '#7f9fb8',
  '#ca8971',
  '#e7d9c5',
  '#646b73',
  '#3b4144',
]
export const catalog: [string, string, number, number, number, string, string][] = [
  ['sofa', 'ソファ', 180, 80, 74, '#94ae99', 'リビング'],
  ['table', 'テーブル', 105, 55, 40, '#dcb688', 'リビング'],
  ['chair', 'チェア', 55, 54, 85, '#708391', 'リビング'],
  ['plant', '観葉植物', 40, 40, 130, '#659163', 'リビング'],
  ['bed', 'ベッド', 120, 200, 50, '#b0c5ce', '寝室・収納'],
  ['shelf', 'シェルフ', 90, 35, 155, '#c69f78', '寝室・収納'],
  ['desk', '仕事机', 140, 80, 72, '#cca477', 'デスク'],
  ['music', '音楽机', 140, 70, 72, '#deb17e', '音楽'],
  ['piano', '電子ピアノ', 130, 35, 76, '#45484c', '音楽'],
  ['guitars', 'ギターラック', 70, 45, 105, '#b77646', '音楽'],
  ['amp', 'アンプ', 36, 20, 23, '#ccae82', '音楽'],
  ['speaker', 'スピーカー', 26, 30, 87, '#494c50', '音楽'],
  ['dining', 'ダイニング', 130, 75, 72, '#e1c39e', 'リビング'],
  ['tv', 'テレビ台', 140, 40, 42, '#a37d5b', 'リビング'],
  ['stool', 'スツール', 38, 38, 44, '#d4996a', 'リビング'],
  ['plain', 'デスク', 120, 60, 72, '#deb17e', 'デスク'],
  ['chest', 'チェスト', 85, 42, 75, '#d7bc97', '寝室・収納'],
  ['box', 'その他の家具', 60, 60, 65, '#cecac2', 'その他'],
]
export function uuid() {
  return crypto.randomUUID()
}
export function make(kind: string, x: number, y: number, rot = 0): Piece {
  const def = catalog.find((c) => c[0] === kind)
  if (!def) throw Error('不明な家具')
  const [, name, w, d, h, color] = def
  return { id: uuid(), kind, name, w, d, h, color, x, y, rot }
}
export const norm = (a: number) => ((a % 360) + 360) % 360
export const clamp = (n: number, min: number, max: number) => Math.min(max, Math.max(min, n))
export function bounds(a: Piece): Box {
  const [w, d] = a.rot % 180 ? [a.d, a.w] : [a.w, a.d]
  return { x: a.x - w / 2, y: a.y - d / 2, w, d }
}
export const overlap = (a: Box, b: Box) =>
  a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.d && a.y + a.d > b.y
export function gap(a: Box, b: Box) {
  return Math.hypot(
    Math.max(0, a.x - b.x - b.w, b.x - a.x - a.w),
    Math.max(0, a.y - b.y - b.d, b.y - a.y - a.d),
  )
}
export function solids(h: House, p: Plan) {
  return h.walls.map((b) => (b.kind === 'slider' && p.open ? { ...b, w: Math.round(b.w / 3) } : b))
}
export function inspect(h: House, p: Plan, item: Piece) {
  const a = bounds(item)
  const issues: string[] = [],
    caution: string[] = []
  const limits = [a.x, a.y, h.width - a.x - a.w, h.depth - a.y - a.d]
  const values = [...limits]
  let nearest = '',
    dist = Infinity
  if (limits.some((n) => n < 0)) issues.push('外周')
  function test(b: Box) {
    if (a.y < b.y + b.d && a.y + a.d > b.y) {
      if (b.x + b.w <= a.x) values[0] = Math.min(values[0], a.x - b.x - b.w)
      if (b.x >= a.x + a.w) values[2] = Math.min(values[2], b.x - a.x - a.w)
    }
    if (a.x < b.x + b.w && a.x + a.w > b.x) {
      if (b.y + b.d <= a.y) values[1] = Math.min(values[1], a.y - b.y - b.d)
      if (b.y >= a.y + a.d) values[3] = Math.min(values[3], b.y - a.y - a.d)
    }
  }
  for (const b of solids(h, p)) {
    if (b.kind === 'clear') {
      if (overlap(a, b)) caution.push('窓際の梁（要確認）')
      continue
    }
    if (overlap(a, b))
      issues.push(
        b.kind === 'slider'
          ? '3枚扉'
          : b.kind === 'wall'
            ? '壁・柱'
            : b.kind === 'window'
              ? '窓'
              : '造り付け設備',
      )
    test(b)
  }
  for (const [x, y, r, start, sweep] of h.doors) {
    const angle = ((start + sweep / 2) * Math.PI) / 180
    const quadrant = {
      x: x + (Math.cos(angle) < 0 ? -r : 0),
      y: y + (Math.sin(angle) < 0 ? -r : 0),
      w: r,
      d: r,
    }
    if (overlap(a, quadrant) && gap(a, { x, y, w: 0, d: 0 }) < r) caution.push('ドアの可動域')
  }
  for (const f of p.items) {
    if (f.id === item.id) continue
    const b = bounds(f),
      n = gap(a, b)
    if (overlap(a, b)) issues.push(f.name)
    if (n < dist) {
      dist = n
      nearest = f.name
    }
    test(b)
  }
  return { issues: [...new Set(issues)], caution: [...new Set(caution)], nearest, dist, values }
}
export function findSpot(h: House, p: Plan, f: Piece, x: number, y: number) {
  for (let radius = 0; radius < Math.max(h.width, h.depth); radius += 10) {
    for (let i = -radius; i <= radius; i += 10) {
      for (const [dx, dy] of [
        [i, -radius],
        [i, radius],
        [radius, i],
        [-radius, i],
      ]) {
        f.x = x + dx
        f.y = y + dy
        const b = bounds(f)
        if (b.x < 0 || b.y < 0 || b.x + b.w > h.width || b.y + b.d > h.depth) continue
        const res = inspect(h, p, f)
        if (!res.issues.length && !res.caution.length) return
      }
    }
  }
  f.x = x
  f.y = y
}
export function active(s: State) {
  return s.plans.find((p) => p.id === s.active) ?? s.plans[0]
}
export function valid(s: State) {
  const n = (v: number, l: number, u: number) => Number.isFinite(v) && v >= l && v <= u
  const str = (v: string) => typeof v === 'string' && v.length > 0 && v.length <= 100
  const id = (v: string) => str(v) && /^[a-z0-9_-]+$/i.test(v)
  const { width: w, depth: d } = s.house
  const camera = (v: View) =>
    n(v.x, 0, w) &&
    n(v.y, 0, d) &&
    n(v.eye, 30, 220) &&
    n(v.angle, 0, 360) &&
    n(v.tilt, -65, 65) &&
    n(v.fov, 35, 110)
  const unique = (items: { id: string }[]) =>
    Array.isArray(items) && new Set(items.map((o) => o.id)).size === items.length
  return (
    unique(s.plans) &&
    s.plans.length <= 100 &&
    s.plans.some((p) => p.id === s.active) &&
    s.plans.every(
      (p) =>
        id(p.id) &&
        str(p.name) &&
        typeof p.open === 'boolean' &&
        camera(p.camera) &&
        Array.isArray(p.views) &&
        p.views.length <= 80 &&
        p.views.every((v) => camera(v) && str(v.name)) &&
        unique(p.items) &&
        p.items.length <= 160 &&
        p.items.every(
          (i) =>
            id(i.id) &&
            str(i.name) &&
            catalog.some((c) => c[0] === i.kind) &&
            n(i.x, 0, w) &&
            n(i.y, 0, d) &&
            n(i.rot, 0, 359) &&
            i.rot % 90 === 0 &&
            n(i.w, 5, 600) &&
            n(i.d, 5, 600) &&
            n(i.h, 5, 300) &&
            typeof i.color === 'string' &&
            /^#[a-f0-9]{6}$/i.test(i.color),
        ),
    )
  )
}
export function sample(): State {
  const camera = { x: 490, y: 365, angle: 310, eye: 145, tilt: -12, fov: 80 }
  const house: House = {
    width: 600,
    depth: 440,
    notes: ['サンプルのワンルーム。図の上がY軸の原点です。'],
    labels: [[270, 180, '洋室', '']],
    doors: [[100, 425, 78, 0, -90]],
    floors: [{ kind: 'wood', x: 0, y: 0, w: 600, d: 440 }],
    walls: [
      { kind: 'wall', x: 0, y: 0, w: 600, d: 15 },
      { kind: 'wall', x: 0, y: 0, w: 15, d: 440 },
      { kind: 'wall', x: 0, y: 425, w: 100, d: 15 },
      { kind: 'wall', x: 178, y: 425, w: 422, d: 15 },
      { kind: 'wall', x: 585, y: 0, w: 15, d: 120 },
      { kind: 'wall', x: 585, y: 320, w: 15, d: 120 },
      { kind: 'window', x: 585, y: 120, w: 15, d: 200, h: 10 },
    ],
  }
  const items = [
    make('music', 125, 58),
    make('chair', 125, 135),
    make('piano', 40, 175, 270),
    make('sofa', 340, 370, 180),
    make('table', 335, 265),
    make('plant', 557, 185),
    make('bed', 441, 85, 270),
  ]
  return {
    revision: 1,
    house,
    active: 'sample',
    plans: [
      {
        id: 'sample',
        name: 'ワンルーム',
        items,
        camera,
        views: [{ ...camera, name: '入口から' }],
        open: true,
      },
    ],
  }
}
