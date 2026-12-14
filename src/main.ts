import './style.css'
import {
  Armchair,
  Box,
  Camera,
  ChevronDown,
  CircleCheck,
  CircleHelp,
  Columns2,
  Copy,
  Download,
  Ellipsis,
  Expand,
  Hand,
  type IconNode,
  Image,
  Maximize,
  Minus,
  MousePointer2,
  Pencil,
  Plus,
  Redo2,
  RotateCcw,
  RotateCw,
  Ruler,
  Scan,
  Search,
  Settings2,
  SlidersHorizontal,
  Trash2,
  TriangleAlert,
  Undo2,
  Video,
  X,
} from 'lucide'
import { esc, floor, iconArt, layer, measureLine } from './draw'
import {
  active,
  bounds,
  catalog,
  clamp,
  findSpot,
  inspect,
  make,
  norm,
  type Piece,
  type Plan,
  palette,
  type State,
  uuid,
  type View,
} from './model'
import { Studio } from './scene'

const icons: Record<string, IconNode> = {
  Armchair,
  Box,
  Camera,
  ChevronDown,
  CircleCheck,
  CircleHelp,
  Columns2,
  Copy,
  Download,
  Ellipsis,
  Expand,
  Hand,
  Image,
  Maximize,
  Minus,
  MousePointer2,
  Pencil,
  Plus,
  Redo2,
  RotateCcw,
  RotateCw,
  Ruler,
  Scan,
  Search,
  Settings2,
  SlidersHorizontal,
  Trash2,
  TriangleAlert,
  Undo2,
  Video,
  X,
}
function icon(name: string) {
  return (
    '<svg class="ico" aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linejoin="round" stroke-linecap="round">' +
    icons[name]
      .map(
        ([t, attr]) =>
          '<' +
          t +
          ' ' +
          Object.entries(attr)
            .map(([k, v]) => `${k}="${v}"`)
            .join(' ') +
          '/>',
      )
      .join('') +
    '</svg>'
  )
}
const $ = <T extends Element = HTMLElement>(sel: string) => document.querySelector(sel) as T
const $$ = (sel: string) => [...document.querySelectorAll<HTMLElement>(sel)]
const flat = $('#flat'),
  render = $('#render'),
  stage = $('#stage'),
  preview = $('#preview'),
  svg = $<SVGSVGElement>('#plan')
const dialog = $<HTMLDialogElement>('#popup')
const button = (act: string, i: string, t: string, cls = '', title = '') =>
  `<button data-act="${act}" class="${cls}" title="${esc(title || t)}">${i ? icon(i) : ''}${esc(t)}</button>`
const option = (value: string, label: string, on: boolean) =>
  `<option value="${esc(value)}" ${on ? 'selected' : ''}>${esc(label)}</option>`
const check = (key: string, label: string, on: boolean) =>
  `<label class="check"><input type="checkbox" data-opt="${key}" ${on ? 'checked' : ''}>${label}</label>`
const html = (sel: string, s: string) => {
  const el = $(sel)
  if (el.innerHTML !== s) el.innerHTML = s
}
function toast(s: string) {
  $('#toast').textContent = s
  clearTimeout(timer)
  timer = window.setTimeout(() => ($('#toast').textContent = ''), 2600)
}
let timer = 0
for (const e of $$('[data-i]')) e.outerHTML = icon(e.dataset.i || '')
for (const el of $$('button[title]')) el.setAttribute('aria-label', el.title)
async function api(path: string, body?: unknown, method = 'GET') {
  const res = await fetch(`/api/${path}`, {
    method,
    headers: { 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  })
  const data = await res.json()
  if (!res.ok) throw Object.assign(new Error(data.error), { status: res.status })
  return data
}
let state: State = await api('state')
const initial: State = await api('initial')
const h = state.house
const plan = () => active(state)
const sel = () => plan().items.find((i) => i.id === focus)
let focus = plan().items[0]?.id || ''
let mode: 'plan' | 'orbit' | 'camera' = 'plan',
  tool: 'select' | 'pan' | 'ruler' = 'select',
  bigMap = false
let zoom = 1,
  cx = h.width / 2,
  cy = h.depth / 2,
  scale = 1,
  showList = false
let snap = true,
  showGap = true,
  labels = true
let studio: Studio | undefined,
  glFailed = false
let drag: Drag | undefined
let marker: { a: number[]; b: number[] } | undefined
const undo: string[] = [],
  redo: string[] = []
const snapshot = () => JSON.stringify({ active: state.active, plans: state.plans })
function stack(a: string[], s: string) {
  a.push(s)
  if (a.length > 80) a.shift()
}
function restore(s: string) {
  Object.assign(state, JSON.parse(s))
  if (!sel()) focus = ''
  commit()
}
function changed(before: string) {
  if (snapshot() !== before) {
    stack(undo, before)
    redo.length = 0
    commit()
  } else draw()
}
function edit(fn: () => void) {
  const before = snapshot()
  fn()
  changed(before)
}
let dirty = false,
  writing: Promise<void> | undefined,
  saveId = 0,
  conflict = false
function status(s: string) {
  html('#sync', (s === '保存済み' ? icon('CircleCheck') : '') + esc(s))
}
function commit() {
  dirty = true
  status('保存中…')
  clearTimeout(saveId)
  saveId = window.setTimeout(() => void flush(), 210)
  draw()
}
function flush() {
  if (writing) return writing
  writing = (async () => {
    while (dirty && !conflict && !drag && !sliderStart) {
      dirty = false
      try {
        const r = await api(
          'state',
          { revision: state.revision, plans: state.plans, active: state.active },
          'PUT',
        )
        state.revision = r.revision
        if (!dirty) status('保存済み')
      } catch (err) {
        dirty = true
        if ((err as { status: number }).status === 409) {
          conflict = true
          status('競合あり')
          resolveConflict()
        } else {
          status('未保存')
          toast('保存できません。接続と入力値を確認してください。')
        }
        break
      }
    }
  })().finally(() => {
    writing = undefined
  })
  return writing
}
function resolveConflict() {
  modal(
    '別の画面で更新されました',
    '<p>この配置を別案として残すか、最新の保存状態を開けます。</p><div class="buttonrow">' +
      button('reload', '', '最新を開く', 'line') +
      button('keep', '', '別案に保存', 'primary') +
      '</div>',
    false,
    false,
  )
}
window.addEventListener('beforeunload', (e) => {
  if (dirty || writing) {
    e.preventDefault()
    e.returnValue = true
  }
})
document.addEventListener('visibilitychange', () => {
  if (document.hidden) void flush()
})
setInterval(async () => {
  if (
    conflict ||
    writing ||
    drag ||
    sliderStart ||
    dialog.open ||
    document.hidden ||
    document.activeElement?.matches('input,select')
  )
    return
  if (dirty) {
    void flush()
    return
  }
  try {
    const { revision } = await api('version')
    if (!dirty && !writing && !conflict && $('#sync').textContent === '接続待ち') status('保存済み')
    if (revision !== state.revision) {
      const fresh = await api('state')
      if (
        !dirty &&
        !writing &&
        !drag &&
        !dialog.open &&
        !sliderStart &&
        !document.activeElement?.matches('input,select') &&
        fresh.revision > state.revision
      ) {
        state = fresh
        undo.length = redo.length = 0
        if (!sel()) focus = ''
        draw()
        toast('別の画面からの変更を反映しました')
      }
    }
  } catch {
    status('接続待ち')
  }
}, 2000)
function options(exclude = '') {
  return state.plans
    .filter((v) => v.id !== exclude)
    .map((p) => option(p.id, p.name, state.active === p.id))
    .join('')
}
function fit() {
  zoom = 1
  cx = h.width / 2
  cy = h.depth / 2
  if (studio) {
    studio.zoom = 1
    studio.yaw = -13
    studio.elevation = 51
  }
}
function choose(id: string) {
  if (!state.plans.some((p) => p.id === id)) return
  edit(() => {
    state.active = id
    focus = plan().items[0]?.id || ''
    marker = undefined
    fit()
  })
}
function setMode(m: typeof mode) {
  mode = m
  tool = 'select'
  marker = undefined
  bigMap = false
  mobile('main')
  draw()
}
function mobile(side: string) {
  document.body.className = side === 'main' ? '' : side
}
function switchFocus(id: string) {
  focus = id
  tool = 'select'
  marker = undefined
  if (mode === 'camera') mode = 'plan'
  if (sel() && zoom > 1.2) {
    const f = sel()
    if (f) {
      cx = f.x
      cy = f.y
    }
  }
  draw()
}
function add(kind: string, pos?: number[], copy?: Piece) {
  if (plan().items.length >= 160) {
    toast('1案につき家具は160点までです')
    return
  }
  const x = pos?.[0] ?? copy?.x ?? Math.round(cx),
    y = pos?.[1] ?? copy?.y ?? Math.round(cy)
  const f = copy ? { ...copy, id: uuid() } : make(kind, x, y)
  if (!pos) findSpot(h, plan(), f, x, y)
  else {
    f.x = clamp(x, 0, h.width)
    f.y = clamp(y, 0, h.depth)
  }
  tool = 'select'
  if (mode === 'camera') mode = 'plan'
  mobile('main')
  edit(() => {
    plan().items.push(f)
    focus = f.id
  })
}
function remove() {
  if (sel())
    edit(() => {
      plan().items = plan().items.filter((i) => i.id !== focus)
      focus = ''
    })
}
function rotate(delta: number) {
  const f = sel()
  if (f) edit(() => (f.rot = norm(f.rot + delta)))
}
function layoutIssue() {
  const rows = plan()
    .items.map((f) => ({ f, ...inspect(h, plan(), f) }))
    .filter((v) => v.issues.length || v.caution.length)
  const el = $('#issues')
  el.classList.toggle('warn', rows.length > 0)
  el.innerHTML = rows.length
    ? `${icon('TriangleAlert')}配置を確認 · ${rows.length}件`
    : `${icon('CircleCheck')}家具の重なりなし`
  return rows
}
const category = $<HTMLSelectElement>('#category'),
  search = $<HTMLInputElement>('#search')
category.innerHTML = ['すべての家具', ...new Set(catalog.map((i) => i[6]))]
  .map((v) => option(v, v, false))
  .join('')
function cards() {
  const match = (s: string) => s.toLowerCase().includes(search.value.toLowerCase().trim())
  $('#cards').classList.toggle('list', showList)
  category.hidden = showList
  $('[data-act=library]').classList.toggle('active', !showList)
  $('[data-act=placed]').classList.toggle('active', showList)
  $('[data-act=placed]').textContent = `配置済み ${plan().items.length}`
  $('#drag-tip').hidden = showList
  const list = showList
    ? plan()
        .items.filter((f) => match(f.name))
        .map(
          (f) =>
            `<button data-select="${f.id}" class="${focus === f.id ? 'active' : ''}">${iconArt(f.kind, f.color)}<span>${esc(f.name)}<small>${f.w} × ${f.d} cm</small></span></button>`,
        )
    : catalog
        .filter((c) => match(c[1]) && (!category.selectedIndex || category.value === c[6]))
        .map(
          ([id, n, w, d, , color]) =>
            `<button class="tile" data-kind="${id}" title="${n}　${w} × ${d} cm">${iconArt(id, color)}${n}</button>`,
        )
  html('#cards', list.join('') || '<small>該当なし</small>')
}
search.oninput = cards
category.onchange = cards
function field(key: string, label: string, value: number, min: number, max: number) {
  return `<label>${label}<input data-key="${key}" type="number" min="${min}" max="${max}" step="1" value="${value}"></label>`
}
function slider(key: string, label: string, value: number, min: number, max: number, unit: string) {
  return `<label><span class="between">${label}<b id="n-${key}">${value}${unit}</b></span><input type="range" data-range="${key}" min="${min}" max="${max}" value="${value}" data-unit="${unit}"></label>`
}
function distances() {
  const f = sel()
  if (!f || !$('#distance')) return
  const { issues, caution, values, dist, nearest } = inspect(h, plan(), f)
  const warning = [...issues.map((v) => `${v}と重なっています`), ...caution].map(esc).join('・')
  html(
    '#distance',
    '<div class="between"><h3>周囲の空き</h3><small>cm</small></div>' +
      (warning ? `<p class="warning">${warning}</p>` : '') +
      '<div class="stat">' +
      values
        .map(
          (v, i) =>
            '<span class="muted">' +
            ['左', '上', '右', '下'][i] +
            ' <b style="color:#273436">' +
            (issues.length ? '–' : Math.round(v * 10) / 10) +
            '</b></span>',
        )
        .join('') +
      '</div>' +
      (nearest
        ? '<div class="stat"><span class="muted">最寄りの家具</span><b>' +
          esc(nearest) +
          ' · ' +
          Math.round(dist * 10) / 10 +
          '</b></div>'
        : ''),
  )
}
function viewControls() {
  const v = plan().camera
  return (
    '<div class="head"><h2>カメラ</h2>' +
    button('expand', 'Expand', bigMap ? '映像を拡大' : '図を拡大') +
    '</div><div class="section">' +
    slider('angle', '向き', v.angle, 0, 359, '°') +
    slider('eye', '目線の高さ', v.eye, 30, 220, ' cm') +
    slider('tilt', '上下の傾き', v.tilt, -65, 65, '°') +
    slider('fov', '水平画角', v.fov, 35, 110, '°') +
    '<div class="fields two">' +
    field('x', 'X（cm）', v.x, 0, h.width) +
    field('y', 'Y（cm）', v.y, 0, h.depth) +
    '</div>' +
    '<small>図をクリックして移動。扇の先をドラッグして向きを調整できます。</small>' +
    button('bookmark', 'Plus', 'この視点を登録', 'line') +
    '</div>'
  )
}
function inspector() {
  const f = sel()
  const camera = mode === 'camera'
  const view = plan().camera
  if (camera) html('#props', viewControls())
  else if (f) {
    html(
      '#props',
      '<div class="head"><h2>家具の編集</h2>' +
        button('clear', 'X', '', '', '選択を解除') +
        '</div>' +
        '<div class="section"><input id="name" aria-label="家具名" maxlength="45" value="' +
        esc(f.name) +
        '">' +
        '<div class="between"><h3>サイズ</h3><small>cm</small></div><div class="fields">' +
        field('w', '幅', f.w, 5, 600) +
        field('d', '奥行き', f.d, 5, 600) +
        field('h', '高さ', f.h, 5, 300) +
        '</div>' +
        '<div class="between"><span class="field">回転</span><div class="row">' +
        button('ccw', 'RotateCcw', '', 'line', '左に90°回転') +
        '<b style="min-width:40px;text-align:center">' +
        f.rot +
        '°</b>' +
        button('cw', 'RotateCw', '', 'line', '右に90°回転（R）') +
        '</div></div>' +
        '<div class="colors">' +
        palette
          .map(
            (col) =>
              `<button data-color="${col}" class="${col === f.color ? 'chosen' : ''}" style="background:${col}" title="色 ${col}"></button>`,
          )
          .join('') +
        `<input id="custom" type="color" value="${f.color}" aria-label="色を指定"></div>` +
        '<div class="buttonrow">' +
        button('duplicate', 'Copy', '複製', 'line') +
        button('delete', 'Trash2', '削除', 'line danger') +
        '</div></div><div class="section" id="distance"></div>',
    )
    distances()
  } else
    html(
      '#props',
      '<div class="head"><h2>レイアウト</h2>' +
        button('manage', 'Ellipsis', '', '', 'レイアウトを管理') +
        '</div><div class="section"><h2>' +
        esc(plan().name) +
        '</h2><small>家具 ' +
        plan().items.length +
        ' 点</small>' +
        button('copyPlan', 'Copy', '別案を作る', 'line') +
        button('help', 'CircleHelp', '図面と操作方法', 'line') +
        '</div>',
    )
  const title = plan().views.find(
    (o) =>
      o.x === view.x &&
      o.y === view.y &&
      o.angle === view.angle &&
      o.eye === view.eye &&
      o.fov === view.fov &&
      o.tilt === view.tilt,
  )?.name
  html(
    '#caption',
    '<div class="between"><h3>' +
      (camera && !bigMap ? 'カメラ位置' : esc(title || '視点プレビュー')) +
      '</h3>' +
      button(camera ? 'expand' : 'camera', 'Expand', camera ? '切り替え' : '視点を編集') +
      '</div>',
  )
  html(
    '#extra',
    camera
      ? '<div class="section"><h3>登録した視点</h3>' +
          plan()
            .views.map(
              (v, i) =>
                `<div class="view"><button data-view="${i}">${icon('Video')}${esc(v.name)}</button><button data-drop="${i}" title="視点を削除">${icon('X')}</button></div>`,
            )
            .join('') +
          '</div>'
      : '',
  )
}
function inMini() {
  return mode === 'camera' && !bigMap
}
function updateLayout() {
  const mapSmall = inMini(),
    main3 = mode === 'orbit' || mapSmall
  const mount = $('#mount')
  const set = (el: HTMLElement, parent: HTMLElement) => {
    if (el.parentElement !== parent) parent.append(el)
  }
  set(flat, mapSmall ? preview : mount)
  set(render, main3 ? mount : preview)
  flat.hidden = mode === 'orbit'
  preview.parentElement?.toggleAttribute('hidden', mode === 'orbit')
  $('#bottom').hidden = mapSmall
  $('#scale').hidden = mode !== 'plan' || zoom > 2
  $('#ratio').textContent = `${Math.round(100 * (mode === 'orbit' ? (studio?.zoom ?? 1) : zoom))}%`
  flat.className =
    mode === 'camera' ? 'cam' : tool === 'pan' ? 'pan' : tool === 'ruler' ? 'rule' : ''
  const caption =
    mode === 'orbit'
      ? 'ドラッグで回転・スクロールで拡大'
      : mode === 'camera'
        ? mapSmall
          ? 'ドラッグで見回す・矢印キーで移動'
          : '図をクリックしてカメラを移動'
        : tool === 'ruler'
          ? 'ドラッグして距離を測定'
          : tool === 'pan'
            ? 'ドラッグして図を移動'
            : ''
  html('#context', caption ? `<span>${caption}</span>` : '')
  for (const el of $$('.modes button, .group button'))
    el.classList.toggle('active', el.dataset.act === mode || el.dataset.act === tool)
  for (const act of ['ruler', 'pan'])
    ($(`[data-act=${act}]`) as HTMLButtonElement).disabled = mode !== 'plan'
  ;($('[data-act=undo]') as HTMLButtonElement).disabled = !undo.length
  ;($('[data-act=redo]') as HTMLButtonElement).disabled = !redo.length
}
let floorKey = ''
function map() {
  if (mode === 'orbit' || !flat.clientWidth || !flat.clientHeight) return
  const w = flat.clientWidth,
    d = flat.clientHeight,
    mini = inMini()
  const margin = mini ? 8 : Math.min(w * 0.078, 60)
  scale =
    Math.min((w - margin * 2) / h.width, Math.max(d * 0.46, d - (mini ? 14 : 128)) / h.depth) *
    (mini ? 1 : zoom)
  const x = (mini ? h.width / 2 : cx) - w / 2 / scale - (mini ? 0 : (margin * 0.44) / scale),
    y = (mini ? h.depth / 2 : cy) - (d / 2 - (mini ? 0 : 12)) / scale
  svg.setAttribute('viewBox', [x, y, w / scale, d / scale].join(' '))
  const key = String(plan().open)
  if (floorKey !== key) {
    html('#floor', floor(h, plan().open))
    floorKey = key
  }
  html(
    '#items',
    layer(
      h,
      plan(),
      scale,
      mode === 'plan' ? focus : '',
      showGap && !mini,
      mode === 'camera',
      labels && !mini,
    ),
  )
  if (marker && tool === 'ruler') {
    const { a, b } = marker
    html(
      '#measure',
      measureLine(
        a[0],
        a[1],
        b[0],
        b[1],
        scale,
        `${Math.round(Math.hypot(b[0] - a[0], b[1] - a[1]) * 10) / 10} cm`,
      ),
    )
  } else html('#measure', '')
  html('#scale', `1 m<div style="width:${100 * scale}px"></div>`)
}
let frame = 0
function paint() {
  const w = render.clientWidth,
    d = render.clientHeight
  if (!w || !d || glFailed) return
  try {
    studio ??= new Studio()
    const a = mode === 'orbit' ? w / d : 1.5
    const width = Math.min(w, d * a),
      height = Math.min(d, w / a)
    const ratio = Math.min(2, devicePixelRatio, 1700 / width)
    const canvas = studio.render(
      h,
      plan(),
      Math.round(width * ratio),
      Math.round(height * ratio),
      mode === 'orbit',
    )
    canvas.style.width = `${width}px`
    canvas.style.height = `${height}px`
    if (canvas.parentElement !== render) render.replaceChildren(canvas)
  } catch (err) {
    console.error(err)
    glFailed = true
    render.textContent = '3Dの表示には WebGL 2 が必要です'
  }
}
function repaint() {
  cancelAnimationFrame(frame)
  frame = requestAnimationFrame(paint)
}
function draw() {
  html('#layouts', options())
  $<HTMLSelectElement>('#layouts').value = state.active
  const door = $('#door')
  door.hidden = !h.walls.some((b) => b.kind === 'slider')
  door.textContent = `3枚扉 ${plan().open ? '開' : '閉'}`
  door.classList.toggle('on', plan().open)
  cards()
  updateLayout()
  inspector()
  layoutIssue()
  map()
  repaint()
}
new ResizeObserver(() => {
  map()
  repaint()
}).observe(stage)
new ResizeObserver(() => {
  map()
  repaint()
}).observe(preview)

type Drag = {
  id: number
  start: number[]
  screen: number[]
  origin: number[]
  op: string
  before: string
  kind?: string
  moved?: boolean
  camera: View
}
function point(e: MouseEvent) {
  const rect = flat.getBoundingClientRect(),
    b = svg.viewBox.baseVal
  return [(e.clientX - rect.x) / scale + b.x, (e.clientY - rect.y) / scale + b.y]
}
function begin(e: PointerEvent, op: string, origin: number[] = [], kind?: string) {
  drag = {
    id: e.pointerId,
    start: point(e),
    screen: [e.clientX, e.clientY],
    origin,
    op,
    before: snapshot(),
    kind,
    camera: { ...plan().camera },
  }
}
function moveCam(x: number, y: number) {
  plan().camera.x = clamp(Math.round(x), 0, h.width)
  plan().camera.y = clamp(Math.round(y), 0, h.depth)
}
function angleTo(x: number, y: number) {
  const v = plan().camera
  v.angle = norm(Math.round((Math.atan2(x - v.x, v.y - y) / Math.PI) * 180))
}
function syncCam() {
  for (const el of $$('input[data-range],#props [data-key]') as HTMLInputElement[]) {
    const key = (el.dataset.range || el.dataset.key) as keyof View
    if (el !== document.activeElement || !el.dataset.range) el.value = String(plan().camera[key])
    if (el.dataset.range) $(`#n-${key}`).textContent = el.value + el.dataset.unit
  }
  map()
  repaint()
}
let space = false,
  suppressClick = false
flat.onpointerdown = (e) => {
  if (drag) return
  e.preventDefault()
  flat.setPointerCapture(e.pointerId)
  const target = e.target as Element
  const v = plan().camera
  if (mode === 'camera') {
    const cam = target.closest<SVGElement>('[data-cam]')?.dataset.cam
    begin(e, cam === 'angle' ? 'aim' : 'locate', [v.x, v.y])
    if (!cam) {
      const [x, y] = point(e)
      moveCam(x, y)
      if (drag) (drag as Drag).origin = [v.x, v.y]
      syncCam()
    }
    return
  }
  if (tool === 'ruler') {
    begin(e, 'ruler')
    marker = { a: point(e), b: point(e) }
    map()
    return
  }
  const id = target.closest<SVGElement>('[data-id]')?.dataset.id
  if (space || tool === 'pan' || !id || e.button === 1) {
    begin(e, 'pan', [cx, cy])
    return
  }
  focus = id
  const f = sel()
  if (f) {
    const corner = target.closest<SVGElement>('[data-corner]')?.dataset.corner
    if (corner) {
      const b = bounds(f)
      begin(e, 'resize', [f.x, f.y, b.w, b.d, ...corner.split(',').map(Number)])
    } else begin(e, 'move', [f.x, f.y])
    map()
    inspector()
    cards()
  }
}
render.onpointerdown = (e) => {
  if (drag || mode === 'plan') return
  e.preventDefault()
  render.setPointerCapture(e.pointerId)
  begin(e, mode === 'orbit' ? 'orbit' : 'look', [studio?.yaw || 0, studio?.elevation || 0])
}
$('#cards').onpointerdown = (e) => {
  const tile = (e.target as Element).closest<HTMLElement>('[data-kind]')
  if (!tile || drag) return
  begin(e, 'new', [], tile.dataset.kind)
}
function grid(n: number, alt: boolean) {
  const size = snap && !alt ? 5 : 1
  return Math.round(n / size) * size
}
document.addEventListener('pointermove', (e) => {
  const a = drag
  if (!a || a.id !== e.pointerId) return
  const dx = e.clientX - a.screen[0],
    dy = e.clientY - a.screen[1]
  if (!a.moved && Math.hypot(dx, dy) < 3) return
  a.moved = true
  const [x, y] = point(e)
  if (a.op === 'move') {
    const f = sel()
    if (f) {
      f.x = clamp(a.origin[0] + grid(x - a.start[0], e.altKey), 0, h.width)
      f.y = clamp(a.origin[1] + grid(y - a.start[1], e.altKey), 0, h.depth)
      map()
      distances()
      layoutIssue()
      repaint()
    }
  } else if (a.op === 'resize') {
    const f = sel()
    if (f) {
      const [ox, oy, w, d, u, v] = a.origin
      const width = clamp(w + u * grid(x - a.start[0], e.altKey), 5, 600)
      const depth = clamp(d + v * grid(y - a.start[1], e.altKey), 5, 600)
      f.x = clamp(ox + (u * (width - w)) / 2, 0, h.width)
      f.y = clamp(oy + (v * (depth - d)) / 2, 0, h.depth)
      f.w = f.rot % 180 ? depth : width
      f.d = f.rot % 180 ? width : depth
      for (const key of ['w', 'd'] as const)
        $<HTMLInputElement>(`[data-key=${key}]`).value = String(f[key])
      map()
      distances()
      layoutIssue()
      repaint()
    }
  } else if (a.op === 'new') {
    let ghost = $('#ghost')
    if (!ghost) {
      ghost = document.createElement('div')
      ghost.id = 'ghost'
      const kind = catalog.find((c) => c[0] === a.kind)
      if (kind) ghost.innerHTML = iconArt(kind[0], kind[5])
      document.body.append(ghost)
    }
    ghost.style.left = `${e.clientX}px`
    ghost.style.top = `${e.clientY}px`
  } else if (a.op === 'ruler') {
    if (marker) marker.b = [x, y]
    map()
  } else if (a.op === 'pan') {
    cx = clamp(a.origin[0] - dx / scale, 0, h.width)
    cy = clamp(a.origin[1] - dy / scale, 0, h.depth)
    map()
  } else if (a.op === 'orbit' && studio) {
    studio.yaw = a.origin[0] - dx * 0.38
    studio.elevation = clamp(a.origin[1] + dy * 0.3, 12, 89)
    repaint()
  } else if (a.op === 'look') {
    plan().camera.angle = norm(Math.round(a.camera.angle - dx * 0.18))
    plan().camera.tilt = clamp(Math.round(a.camera.tilt + dy * 0.18), -65, 65)
    syncCam()
  } else if (a.op === 'locate') {
    moveCam(a.origin[0] + x - a.start[0], a.origin[1] + y - a.start[1])
    syncCam()
  } else if (a.op === 'aim') {
    angleTo(x, y)
    syncCam()
  }
})
function cancelDrag() {
  if (!drag) return
  Object.assign(state, JSON.parse(drag.before))
  drag = undefined
  $('#ghost')?.remove()
  draw()
}
document.addEventListener('pointercancel', cancelDrag)
document.addEventListener('pointerup', (e) => {
  if (!drag || e.pointerId !== drag.id) return
  const a = drag
  drag = undefined
  $('#ghost')?.remove()
  if (a.op === 'new') {
    if (a.moved && a.kind) {
      suppressClick = true
      window.setTimeout(() => (suppressClick = false), 100)
      const [x, y] = point(e),
        box = flat.getBoundingClientRect()
      if (
        !flat.hidden &&
        !inMini() &&
        e.clientX >= box.left &&
        e.clientX <= box.right &&
        e.clientY >= box.top &&
        e.clientY <= box.bottom &&
        x >= 0 &&
        x <= h.width &&
        y >= 0 &&
        y <= h.depth
      )
        add(a.kind, [grid(x, e.altKey), grid(y, e.altKey)])
      else toast('平面図の室内にドロップしてください')
    }
    return
  }
  if (a.op === 'pan' && !a.moved && tool === 'select') focus = ''
  if (a.op === 'ruler' && !a.moved) marker = undefined
  changed(a.before)
})
function zoomTo(factor: number, anchor?: number[]) {
  if (mode === 'orbit' && studio) {
    studio.zoom = clamp(studio.zoom * factor, 0.4, 5)
    repaint()
  } else {
    const old = zoom
    zoom = clamp(zoom * factor, 0.55, 6)
    if (anchor) {
      cx = clamp(anchor[0] + ((cx - anchor[0]) * old) / zoom, 0, h.width)
      cy = clamp(anchor[1] + ((cy - anchor[1]) * old) / zoom, 0, h.depth)
    }
    map()
  }
  updateLayout()
}
stage.addEventListener(
  'wheel',
  (e) => {
    if (inMini() || drag) return
    e.preventDefault()
    zoomTo(Math.exp(-clamp(e.deltaY, -80, 80) * 0.0035), point(e))
  },
  { passive: false },
)
window.addEventListener('blur', () => {
  space = false
  cancelDrag()
})
document.addEventListener('keyup', (e) => {
  if (e.code === 'Space') space = false
})
document.addEventListener('keydown', (e) => {
  if (dialog.open || document.activeElement?.matches('input,select,textarea')) return
  const key = e.key.toLowerCase(),
    mod = e.metaKey || e.ctrlKey,
    f = sel()
  if (key === 'escape') {
    cancelDrag()
    tool = 'select'
    marker = undefined
    mobile('main')
    focus = ''
    draw()
    return
  }
  if (drag) return
  if (e.code === 'Space' && !document.activeElement?.matches('button')) {
    e.preventDefault()
    space = true
  }
  if (mod && key === 'z') {
    e.preventDefault()
    act(e.shiftKey ? 'redo' : 'undo')
    return
  }
  if (mod && key === 's') {
    e.preventDefault()
    void flush()
    return
  }
  if (mod && mode !== 'camera' && key === 'd' && f) {
    e.preventDefault()
    add(f.kind, undefined, f)
    return
  }
  if (mod) return
  if (mode !== 'camera' && f) {
    if (key === 'backspace' || key === 'delete') {
      e.preventDefault()
      remove()
      return
    }
    if (key === 'r') rotate(e.shiftKey ? -90 : 90)
  }
  if (!['arrowup', 'arrowdown', 'arrowleft', 'arrowright'].includes(key)) return
  e.preventDefault()
  const x = Number(key === 'arrowright') - Number(key === 'arrowleft'),
    y = Number(key === 'arrowdown') - Number(key === 'arrowup')
  if (mode === 'camera') {
    const v = plan().camera,
      a = (v.angle * Math.PI) / 180,
      step = e.shiftKey ? 25 : 6
    edit(() =>
      moveCam(
        v.x + step * (x * Math.cos(a) - y * Math.sin(a)),
        v.y + step * (x * Math.sin(a) + y * Math.cos(a)),
      ),
    )
  } else if (f) {
    const step = e.shiftKey ? 10 : 1
    edit(() => {
      f.x = clamp(f.x + step * x, 0, h.width)
      f.y = clamp(f.y + step * y, 0, h.depth)
    })
  }
})
function modal(title: string, body: string, wide = false, closable = true) {
  dialog.classList.toggle('wide', wide)
  dialog.innerHTML =
    '<div class="head"><h2>' +
    esc(title) +
    '</h2>' +
    (closable ? button('close', 'X', '', '', '閉じる') : '') +
    '</div><div class="section">' +
    body +
    '</div>'
  if (!dialog.open) dialog.showModal()
}
dialog.oncancel = (e) => {
  if (conflict) e.preventDefault()
}
dialog.onclick = (e) => {
  if (e.target === dialog && !conflict) dialog.close()
}
function promptName(title: string, value: string, fn: (v: string) => void) {
  modal(
    title,
    '<form><input id="title" aria-label="名前" maxlength="45" required value="' +
      esc(value) +
      '"><div class="buttonrow" style="margin-top:16px"><button class="primary">保存</button></div></form>',
  )
  const input = $<HTMLInputElement>('#title')
  input.focus()
  input.select()
  $<HTMLFormElement>('#popup form').onsubmit = (e) => {
    e.preventDefault()
    if (!input.value.trim()) return
    dialog.close()
    fn(input.value.trim())
  }
}
function compare() {
  if (state.plans.length < 2) {
    toast('先にレイアウトを複製してください')
    return
  }
  const slot = (id: string) =>
    '<div><select aria-label="比較するレイアウト">' +
    options().replace('selected', '').replace(`value="${id}"`, `value="${id}" selected`) +
    '</select><div class="mini-plan"></div></div>'
  modal(
    'レイアウトを比較',
    '<div class="compare">' +
      slot(state.active) +
      slot(state.plans.find((p) => p.id !== state.active)?.id || '') +
      '</div>',
    true,
  )
  for (const select of $$('.compare select') as HTMLSelectElement[]) {
    const show = () => {
      const p = state.plans.find((q) => q.id === select.value)
      if (!p || !select.nextElementSibling) return
      select.nextElementSibling.innerHTML = `<svg viewBox="-90 -40 ${h.width + 126} ${h.depth + 80}">${floor(h, p.open) + layer(h, p, 0.55, '', false, false)}</svg><div class="between"><small>家具 ${p.items.length}点</small><small>重なり ${p.items.filter((f) => inspect(h, p, f).issues.length).length}点</small></div><button data-choose="${p.id}" class="line">この案を開く</button>`
    }
    show()
    select.onchange = show
  }
}
function download(blob: Blob, name: string) {
  const a = document.createElement('a')
  a.href = URL.createObjectURL(blob)
  a.download = name
  a.click()
  setTimeout(() => URL.revokeObjectURL(a.href), 5000)
}
async function picture() {
  if (!studio || glFailed) {
    toast('3Dを読み込めませんでした')
    return
  }
  const canvas = studio.render(h, plan(), 1536, 1024, false)
  const jpg = canvas.toDataURL('image/jpeg', 0.94)
  repaint()
  return jpg
}
async function photo() {
  if (mode !== 'camera') {
    setMode('camera')
    toast('構図を調整して、もう一度「写真用に保存」を押してください')
    return
  }
  await flush()
  if (dirty || conflict || writing) return
  const jpeg = await picture()
  if (!jpeg) return
  const saved = await api('views', { jpeg, revision: state.revision }, 'POST')
  const sentence =
    'Roomnote の視点 ' +
    saved.id +
    '（' +
    plan().name +
    '）を使って、配置とカメラを保った写真風の室内画像を作って。'
  modal(
    '写真用の視点を保存しました',
    '<img alt="保存した構図" src="/api/views/' +
      saved.id +
      '.jpg"><p>このチャットで「今の視点で写真にして」と頼めます。別の視点を保存しても、下の依頼文でこの構図を指定できます。</p><p class="small" id="request">' +
      esc(sentence) +
      '</p><div class="buttonrow">' +
      button('copyText', 'Copy', '依頼文をコピー', 'primary') +
      '</div>',
  )
}
function help() {
  modal(
    '使い方と図面の条件',
    '<p>家具をクリックして追加するか、置きたい場所までドラッグします。四隅をドラッグするとサイズを変更できます。選択した家具は矢印キーで1 cmずつ、Shiftと矢印で10 cmずつ移動します。</p><p>Rで90度回転、⌘Dで複製、Deleteで削除、⌘Zで取り消し。Optionを押しながらドラッグすると1 cm単位で移動できます。</p><p>定規で2点間を測れます。周囲の空きは図の上下左右で、家具・設備・壁までの距離です。赤枠は外接長方形の重なりを示します。</p><p>「視点」で図上の位置と向きを決め、「写真用に保存」で3D画像と配置をこのMacに保存します。写真の生成はチャットで依頼してください。</p>' +
      h.notes.map((n) => `<p class="small">${esc(n)}</p>`).join('') +
      '<div class="buttonrow">' +
      button('export', 'Download', '書き出し', 'line') +
      '</div>',
  )
}

function issueList() {
  const rows = layoutIssue()
  modal(
    '配置の確認',
    rows.length
      ? '<div class="menu">' +
          rows
            .map(
              ({ f, issues, caution }) =>
                '<button data-select="' +
                f.id +
                '">' +
                esc(f.name) +
                '<small>' +
                esc([...issues, ...caution].join('・')) +
                '</small></button>',
            )
            .join('') +
          '</div>'
      : '<p>家具どうしや壁との重なりはありません。</p><p class="small">家具は長方形の範囲で判定します。引き出しや椅子を引くスペースは定規で確認してください。</p>',
  )
}
function manage() {
  const reset = initial.plans.some((p) => p.id === state.active)
  modal(
    'レイアウトの管理',
    '<div class="menu">' +
      button('rename', 'Pencil', '名前を変更') +
      button('copyPlan', 'Copy', '複製して別案を作る') +
      button('compare', 'Columns2', '2案を比較') +
      (reset ? button('reset', 'RotateCcw', 'この案を初期配置に戻す') : '') +
      (state.plans.length > 1 ? button('removePlan', 'Trash2', 'この案を削除', 'danger') : '') +
      '</div>',
  )
}
function copyPlan(p: Plan, name: string) {
  const next = { ...structuredClone(p), name, id: uuid() }
  state.plans.push(next)
  state.active = next.id
}
async function act(a: string) {
  const f = sel()
  switch (a) {
    case 'close':
      dialog.close()
      break
    case 'undo':
      if (undo.length) {
        stack(redo, snapshot())
        restore(undo.pop() as string)
      }
      break
    case 'redo':
      if (redo.length) {
        stack(undo, snapshot())
        restore(redo.pop() as string)
      }
      break
    case 'library':
    case 'placed':
      showList = a === 'placed'
      search.value = ''
      cards()
      break
    case 'plan':
    case 'orbit':
    case 'camera':
      setMode(a)
      break
    case 'pan':
    case 'ruler':
      tool = tool === a ? 'select' : a
      marker = undefined
      draw()
      break
    case 'display':
      modal(
        '表示とスナップ',
        check('snap', '5 cm単位で移動', snap) +
          check('gap', '選択した家具の周囲の空きを表示', showGap) +
          check('labels', '部屋名を表示', labels),
      )
      break
    case 'clear':
      focus = ''
      draw()
      break
    case 'plus':
    case 'minus':
      zoomTo(a === 'plus' ? 1.25 : 0.8)
      break
    case 'fit':
      fit()
      draw()
      break
    case 'cw':
    case 'ccw':
      rotate(a === 'cw' ? 90 : -90)
      break
    case 'duplicate':
      if (f) add(f.kind, undefined, f)
      break
    case 'delete':
      remove()
      break
    case 'issues':
      issueList()
      break
    case 'door':
      edit(() => (plan().open = !plan().open))
      break
    case 'help':
      help()
      break
    case 'photo':
      await photo()
      break
    case 'compare':
      compare()
      break
    case 'copyText':
      try {
        await navigator.clipboard.writeText($('#request').textContent || '')
        $('[data-act=copyText]').textContent = 'コピーしました'
      } catch {
        window.getSelection()?.selectAllChildren($('#request'))
        $('[data-act=copyText]').textContent = '⌘C でコピー'
      }
      break
    case 'manage':
      manage()
      break
    case 'rename':
      promptName('レイアウト名', plan().name, (v) => edit(() => (plan().name = v)))
      break
    case 'copyPlan':
      if (state.plans.length >= 100) {
        modal('これ以上複製できません', '<p>不要な案を削除してください。</p>')
        break
      }
      promptName('別案の名前', `${plan().name} のコピー`, (v) => edit(() => copyPlan(plan(), v)))
      break
    case 'reset':
    case 'removePlan':
      modal(
        a === 'reset' ? '初期配置に戻しますか？' : 'この案を削除しますか？',
        '<p>' +
          esc(plan().name) +
          '</p><div class="buttonrow">' +
          button('close', '', 'キャンセル', 'line') +
          button(
            a === 'reset' ? 'resetOK' : 'removeOK',
            '',
            a === 'reset' ? '元に戻す' : '削除',
            'line danger',
          ) +
          '</div>',
      )
      break
    case 'resetOK': {
      const init = initial.plans.find((p) => p.id === state.active)
      dialog.close()
      if (init)
        edit(() => {
          Object.assign(plan(), structuredClone(init))
          focus = plan().items[0]?.id || ''
          fit()
        })
      break
    }
    case 'removeOK':
      dialog.close()
      if (state.plans.length > 1)
        edit(() => {
          state.plans = state.plans.filter((p) => p.id !== state.active)
          state.active = state.plans[0].id
          focus = ''
          fit()
        })
      break
    case 'bookmark':
      if (plan().views.length >= 80) {
        toast('登録できる視点は1案につき80件です')
        break
      }
      promptName('視点の名前', `視点 ${plan().views.length + 1}`, (name) =>
        edit(() => plan().views.push({ ...plan().camera, name })),
      )
      break
    case 'expand':
      bigMap = !bigMap
      mobile('main')
      fit()
      draw()
      break
    case 'mobile-main':
    case 'mobile-left':
    case 'mobile-right': {
      const side = a.slice(7)
      mobile(document.body.className === side ? 'main' : side)
      draw()
      break
    }
    case 'export':
      modal(
        '書き出し',
        '<div class="menu">' +
          button('svg', 'Scan', '平面図（SVG）') +
          button('jpeg', 'Image', '視点の3D画像（JPEG）') +
          button('json', 'Download', '全レイアウト（JSON）') +
          '</div>',
      )
      break
    case 'svg': {
      const s =
        '<svg xmlns="http://www.w3.org/2000/svg" width="' +
        (h.width + 180) +
        '" height="' +
        (h.depth + 108) +
        '" viewBox="-90 -54 ' +
        (h.width + 180) +
        ' ' +
        (h.depth + 108) +
        '">' +
        floor(h, plan().open) +
        layer(h, plan(), 0.7, '', false, false, labels) +
        '</svg>'
      download(new Blob([s], { type: 'image/svg+xml' }), `${plan().name}.svg`)
      dialog.close()
      break
    }
    case 'jpeg': {
      if (!studio && !glFailed) studio = new Studio()
      const jpeg = await picture()
      if (jpeg) {
        const link = document.createElement('a')
        link.href = jpeg
        link.download = `${plan().name}.jpg`
        link.click()
      }
      dialog.close()
      break
    }
    case 'json':
      download(
        new Blob([JSON.stringify(state, undefined, 2)], { type: 'application/json' }),
        'roomnote.json',
      )
      dialog.close()
      break
    case 'reload':
    case 'keep': {
      const fresh: State = await api('state')
      const previous = plan()
      if (a === 'keep' && fresh.plans.length >= 100) {
        download(
          new Blob([JSON.stringify(state)], { type: 'application/json' }),
          'roomnote-local.json',
        )
        return
      }
      state = fresh
      undo.length = redo.length = 0
      dirty = false
      conflict = false
      dialog.close()
      status('保存済み')
      if (a === 'keep') edit(() => copyPlan(previous, `${previous.name.slice(0, 45)} のコピー`))
      else draw()
      break
    }
  }
}
document.addEventListener('click', (e) => {
  const target = e.target as Element
  const el = target.closest('button')
  if (!el) {
    if (mode === 'plan' && target.closest('#preview')) setMode('camera')
    if (target.closest('#stage')) mobile('main')
    return
  }
  const d = el.dataset
  if (d.act)
    void act(d.act).catch((err) => {
      console.error(err)
      toast('操作できませんでした。保存状況を確認してください。')
    })
  else if (d.kind && !suppressClick) add(d.kind)
  else if (d.select) {
    dialog.close()
    mobile('main')
    switchFocus(d.select)
  } else if (d.choose) {
    dialog.close()
    mobile('main')
    choose(d.choose)
  } else if (d.view !== undefined)
    edit(() => {
      plan().camera = { ...plan().views[Number(d.view)] }
    })
  else if (d.drop !== undefined) edit(() => plan().views.splice(Number(d.drop), 1))
  else if (d.color) {
    const f = sel(),
      color = d.color
    if (f) edit(() => (f.color = color))
  }
})
$<HTMLSelectElement>('#layouts').onchange = (e) => {
  choose((e.target as HTMLSelectElement).value)
  ;(e.target as HTMLElement).blur()
}
let sliderStart = ''
document.addEventListener('input', (e) => {
  const el = e.target as HTMLInputElement
  const key = el.dataset.range as keyof View
  if (!key) return
  sliderStart ||= snapshot()
  plan().camera[key] = el.valueAsNumber
  syncCam()
})
document.addEventListener('change', (e) => {
  const el = e.target as HTMLInputElement
  const f = sel()
  const { key, opt, range } = el.dataset
  if (range && sliderStart) {
    changed(sliderStart)
    sliderStart = ''
    return
  }
  if (opt) {
    if (opt === 'snap') snap = el.checked
    if (opt === 'gap') showGap = el.checked
    if (opt === 'labels') labels = el.checked
    map()
  } else if (key) {
    if (!Number.isFinite(el.valueAsNumber)) {
      inspector()
      return
    }
    const value = clamp(Math.round(el.valueAsNumber), Number(el.min), Number(el.max))
    if (key === 'x' || key === 'y') edit(() => (plan().camera[key] = value))
    else if (f && (key === 'w' || key === 'd' || key === 'h')) edit(() => (f[key] = value))
  } else if (el.id === 'name' && f) edit(() => (f.name = el.value.trim() || f.name))
  else if (el.id === 'custom' && f) edit(() => (f.color = el.value))
})
document.addEventListener('keydown', (e) => {
  if (e.key === 'Enter' && (e.target as Element).matches('#props input'))
    (e.target as HTMLElement).blur()
})
status('保存済み')
draw()
