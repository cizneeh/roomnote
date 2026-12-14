import * as T from 'three'
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js'
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js'
import { mix } from './draw'
import type { House, Piece, Plan, View } from './model'

const rad = Math.PI / 180
// Model coordinates are centimetres. In 3D, +Z follows the plan's downward Y axis.
const white = '#f7f4eb',
  black = '#333638',
  wood = '#ca9a6e',
  metal = '#797c7b'
function builder() {
  const parts: T.BufferGeometry[] = []
  const shape = (
    geo: T.BufferGeometry,
    x: number,
    y: number,
    z: number,
    color: string,
    angle = 0,
  ) => {
    const a = geo.index ? geo.toNonIndexed() : geo
    a.rotateY(-angle * rad)
    a.translate(x, z, y)
    const count = a.getAttribute('position').count
    const c = new T.Color(color),
      rgb = new Float32Array(count * 3)
    for (let i = 0; i < count; i++) c.toArray(rgb, i * 3)
    a.setAttribute('color', new T.BufferAttribute(rgb, 3))
    parts.push(a)
  }
  function box(
    x: number,
    y: number,
    z: number,
    w: number,
    d: number,
    h: number,
    color: string,
    r = 0,
    ang = 0,
  ) {
    shape(
      r ? new RoundedBoxGeometry(w, h, d, 1, r) : new T.BoxGeometry(w, h, d),
      x,
      y,
      z + h / 2,
      color,
      ang,
    )
  }
  const cylinder = (x: number, y: number, z: number, rr: number, h: number, color: string) =>
    shape(new T.CylinderGeometry(rr, rr, h, 20), x, y, z + h / 2, color)
  const ball = (
    x: number,
    y: number,
    z: number,
    w: number,
    d: number,
    h: number,
    color: string,
    ang = 0,
  ) => shape(new T.SphereGeometry(1, 16, 10).scale(w / 2, h / 2, d / 2), x, y, z, color, ang)
  const done = () => {
    const geo = mergeGeometries(parts)
    for (const g of parts) g.dispose()
    const mesh = new T.Mesh(
      geo,
      new T.MeshStandardMaterial({ vertexColors: true, roughness: 0.86 }),
    )
    mesh.castShadow = true
    mesh.receiveShadow = true
    return mesh
  }
  return { box, ball, cylinder, done }
}
function object(i: Piece) {
  const { box, ball, cylinder, done } = builder()
  const { w, d, h, color: col, kind } = i
  const dark = mix(col, -0.21),
    lt = mix(col, 0.18)
  const legs = (width: number, depth: number, height: number, colour: string, t = 4) => {
    for (const u of [-1, 1])
      for (const v of [-1, 1]) box(width * 0.42 * u, depth * 0.39 * v, 0, t, t, height, colour, 1)
  }
  if (['desk', 'music', 'plain', 'table', 'dining'].includes(kind)) {
    legs(w, d, h - 4, kind === 'table' ? dark : black)
    box(0, 0, h - 4, w, d, 4, col, 1)
    if (kind === 'music' || kind === 'desk') {
      const music = kind === 'music'
      const screen = (x: number, size: number) => {
        const y = -d * 0.29
        box(x, y, h, size * 0.37, 15, 1.6, black, 1)
        box(x, y, h + 1, 5, 4, 21, black)
        box(x, y, h + 11, size, 3, size * 0.59, black, 1)
        box(x, y + 1.6, h + 12, size - 2, 0.5, size * 0.59 - 2, music ? '#303d4b' : '#466178')
        if (music)
          for (let j = 0; j < 8; j++) {
            const c = ['#4a968e', '#7e91cc', '#ce976b'][j % 3]
            box(x - size * 0.36, y + 2, h + 15 + 3.4 * j, size * 0.16, 0.5, 2.6, c)
            box(
              x + size * 0.04,
              y + 2,
              h + 15 + 3.4 * j,
              size * (0.22 + (j % 4) * 0.08),
              0.5,
              2.6,
              c,
            )
            box(x + size * 0.34, y + 2, h + 15 + 3.4 * j, size * 0.13, 0.5, 2.6, c)
          }
      }
      if (music) {
        screen(0, w * 0.43)
        for (const side of [-1, 1]) {
          const x = w * 0.4 * side,
            y = -d * 0.28
          box(x, y, h, 20, 22, 5, '#535653', 1)
          box(x, y, h + 5, 18, 22, 29, '#27292b', 2)
          for (const [height, rr] of [
            [15, 13],
            [28, 5],
          ]) {
            ball(x, y + 10, h + height, rr, 4, rr, '#111415')
            ball(x, y + 12, h + height, rr * 0.74, 2, rr * 0.74, '#555858')
            ball(x, y + 12.8, h + height, rr * 0.3, 1, rr * 0.3, black)
          }
        }
        box(-w * 0.32, d * 0.16, h, 22, 14, 5, '#9d493a', 1)
        box(-w * 0.32, d * 0.16 + 7, h + 0.5, 20, 1, 4, black)
      } else {
        screen(-w * 0.23, w * 0.443)
        screen(w * 0.23, w * 0.443)
      }
      box(0, d * 0.26, h, 42, 15, 1.8, white, 0.8)
      for (let j = 0; j < 4; j++) box(0, d * 0.26 - 5 + j * 3, h + 1.8, 38, 2, 0.4, '#d6d6d0')
      ball(32, d * 0.26, h + 1.5, 8, 12, 4, white)
    }
  } else if (kind === 'piano') {
    for (const side of [-1, 1]) box(side * (w / 2 - 4), 0, 0, 4, d * 0.94, h - 10, col, 1)
    box(0, -d * 0.33, 10, w - 7, 4, 21, dark)
    box(0, 0, h - 13, w, d, 9, col, 1)
    box(0, -d * 0.32, h - 5, w, d * 0.36, 5, col, 1)
    const key = (w - 6) / 52
    for (let j = 0; j < 52; j++) {
      const x = -w / 2 + 3 + (j + 0.5) * key
      box(x, d * 0.15, h - 5, key * 0.96, d * 0.62, 3, white, 0.2)
      if ([0, 2, 3, 5, 6].includes(j % 7))
        box(x + key / 2, d * 0.03, h - 2, key * 0.57, d * 0.34, 1.6, '#151619')
    }
    for (const j of [-1, 0, 1]) box(j * 7, 0, 2, 4, 15, 2, '#b3935c')
  } else if (kind === 'guitars') {
    box(0, 0, 1, w, d, 5, black, 2)
    for (const j of [-1, 1]) box((w / 2 - 2) * j, -d * 0.36, 0, 3, 3, h * 0.72, black)
    box(0, -d * 0.36, h * 0.68, w, 4, 3, black)
    for (let j = 0; j < 3; j++) {
      const x = (j - 1) * w * 0.31
      const c = [col, '#292929', '#ebd7a0'][j]
      ball(x, 0, h * 0.22, w * 0.305, d * 0.72, h * 0.34, c, 24)
      ball(x, -2, h * 0.36, w * 0.262, d * 0.56, h * 0.25, c, 24)
      box(x, 0, h * 0.29, 5, 6, h * 0.62, '#7d5234', 0.8)
      box(x, 3, h * 0.35, 4, 0.8, h * 0.54, '#483527')
      for (let k = 0; k < 14; k++) box(x, 3.6, h * (0.42 + k * 0.03), 4.2, 0.4, 0.36, '#d1c49a')
      box(x, 0, h * 0.87, 6, 6, h * 0.13, wood, 1)
      for (let k = 0; k < 3; k++) box(x, 0, h * (0.9 + k * 0.04), 10, 2, 1, metal)
    }
  } else if (kind === 'sofa') {
    legs(w, d, 14, '#65482c', 5)
    box(0, 0, 11, w, d, h * 0.24, dark, 4)
    const n = Math.max(1, Math.round(w / 60))
    for (let j = 0; j < n; j++) {
      const x = (-0.5 + (j + 0.5) / n) * (w - 14),
        a = (w - 14) / n
      box(x, d * 0.09, h * 0.34, a - 1, d * 0.8, h * 0.23, lt, 5)
      box(x, -d * 0.37, h * 0.35, a - 0.5, d * 0.27, h * 0.65, col, 6)
    }
    for (const u of [-1, 1]) {
      box(u * (w / 2 - 4), 0, h * 0.34, 8, d, h * 0.31, col, 3)
      box(u * w * 0.35, -d * 0.12, h * 0.56, 31, 13, 29, '#e8d9bb', 6, 12 * u)
    }
  } else if (kind === 'chair') {
    cylinder(0, 0, 4, 3, h * 0.52, metal)
    for (let j = 0; j < 5; j++) {
      const a = j * 72 * rad
      box(10 * Math.cos(a), 10 * Math.sin(a), 4, 23, 3, 3, black, 1, j * 72)
      ball(21 * Math.cos(a), 21 * Math.sin(a), 3, 6, 6, 6, black)
    }
    box(0, 0, h * 0.43, w * 0.91, d * 0.88, h * 0.12, col, 5)
    box(0, d * 0.38, h * 0.5, w * 0.82, d * 0.21, h * 0.5, dark, 5)
  } else if (kind === 'bed') {
    box(0, 0, 0, w, d, h * 0.52, wood, 3)
    box(0, -d * 0.48, 0, w, 7, h * 1.5, wood, 3)
    box(0, 0, h * 0.49, w, d * 0.97, h * 0.38, white, 5)
    box(0, d * 0.1, h * 0.78, w, d * 0.77, h * 0.22, lt, 6)
    box(0, d * 0.26, h * 0.96, w + 1, d * 0.16, 5, col, 2)
    for (const x of [-0.24, 0.24]) box(x * w, -d * 0.35, h * 0.86, w * 0.45, 38, 11, white, 5)
  } else if (kind === 'plant') {
    cylinder(0, 0, 0, w * 0.29, h * 0.24, '#e6d8c6')
    cylinder(0, 0, h * 0.24, w * 0.26, 1, '#705b49')
    cylinder(0, 0, h * 0.24, 1.5, h * 0.67, '#756147')
    for (let j = 0; j < 18; j++) {
      const a = j * 137.5 * rad
      ball(
        w * 0.21 * Math.cos(a),
        d * 0.21 * Math.sin(a),
        h * (0.45 + j * 0.029),
        w * 0.65,
        d * 0.33,
        h * 0.13,
        [col, lt, dark][j % 3],
        j * 137.5,
      )
    }
  } else if (kind === 'stool') {
    legs(w, d, h - 5, wood)
    cylinder(0, 0, h - 5, w / 2, 5, col)
  } else if (kind === 'shelf') {
    for (let j = 0; j <= 4; j++) box(0, 0, ((h - 4) * j) / 4, w, d, 4, col)
    for (const u of [-1, 1]) box(u * (w / 2 - 2), 0, 0, 4, d, h, col)
    for (let j = 0; j < 3; j++)
      for (let k = 0; k < 6; k++)
        box(
          5 + k * 4 - w * 0.32,
          0,
          4 + (j * (h - 4)) / 4,
          3.4,
          d * 0.72,
          h * 0.15 + (k % 3) * 2,
          [white, '#8d9d98', dark][k % 3],
        )
  } else {
    box(0, 0, 0, w, d, h, col, 2)
    if (kind === 'tv') {
      box(0, 0, h, w * 0.42, 20, 6, black)
      box(0, 0, h + 6, w * 0.9, 6, w * 0.51, black, 2)
    }
    if (kind === 'chest')
      for (let k = 0; k < 3; k++) box(0, d / 2, h * (0.18 + k * 0.32), w * 0.35, 2, 2, black)
    if (kind === 'amp' || kind === 'speaker') box(0, d / 2, h * 0.06, w * 0.9, 1, h * 0.86, black)
  }
  return done()
}
function interior(h: House, open: boolean, orbit: boolean) {
  const { box, cylinder, done } = builder()
  const max = orbit ? 55 : 260
  for (const [j, f] of h.floors.entries()) {
    const x = f.x + f.w / 2,
      y = f.y + f.d / 2
    box(x, y, -6 + j * 0.06, f.w, f.d, 5.9, f.kind === 'tile' ? '#dfdcd5' : '#e2c49c')
    if (!orbit) box(x, y, f.h || 250, f.w, f.d, 3, white)
  }
  for (let y = 0; y < h.depth; y += 15) {
    for (let x = 0; x < h.width; x += 125) {
      const len = Math.min(h.width - x, 125),
        dep = Math.min(h.depth - y, 15)
      const dim = h.floors
        .filter((f) => f.x <= x && f.y <= y && f.x + f.w > x && f.y + f.d > y)
        .at(-1)
      if (dim?.kind !== 'tile')
        box(
          x + len / 2,
          y + dep / 2,
          0.25,
          len - 0.55,
          dep - 0.45,
          0.22,
          ['#dec099', '#e6c9a6', '#e5c499', '#e2c49e'][(x / 125 + y / 15) % 4],
        )
    }
  }
  for (const f of h.walls) {
    const { w, d, kind } = f,
      x = f.x + w / 2,
      y = f.y + d / 2
    const ht = Math.min(max, f.h ?? 260)
    switch (kind) {
      case 'clear':
        break
      case 'window': {
        const s = f.h ?? 10
        if (s > 0) box(x, y, 0, w, d, Math.min(s, max), white)
        if (!orbit) {
          box(x, y, 210, w, d, 50, white)
          box(x, y, s, 3, d, 210 - s, '#dcf1fa')
          for (const u of [-1, 0, 1]) box(x, y + (u * (d - 5)) / 2, s, 10, 4, 210 - s, '#b6b3aa')
          box(x, y, s, w + 6, d, 4, '#f6f3ee')
          const sign = x > h.width / 2 ? -1 : 1
          for (const u of [-1, 1])
            for (let j = 0; j < 5; j++)
              cylinder(
                x + sign * w * 0.69,
                y + u * (d * 0.47 - j * 4),
                s + 3,
                3.2,
                213 - s,
                j % 2 ? '#d5cdbf' : '#e8decf',
              )
        }
        break
      }
      case 'slider':
        for (let j = 0; j < 3; j++)
          box(
            f.x + w / 6 + (open ? 0 : (w / 3) * j),
            f.y + 3 + j * 5,
            0,
            w / 3 - 1,
            4,
            Math.min(206, max),
            '#d5c4af',
          )
        if (!orbit) box(x, y, 206, w, d, 54, white)
        box(x, y, 0.45, w, d, 1, '#b0a08b')
        break
      case 'wall':
        box(x, y, 0, w, d, max, white)
        box(x, y, 0, w + 1, d + 1, 8, '#c9c1b6')
        if (orbit) box(x, y, max, w, d, 2, '#58605e')
        break
      case 'closet':
        box(x, y, 0, w, d, ht - 0.8, '#e3d6c3')
        for (let j = 0; j < 3; j++)
          box(x, y + ((j - 1) * d) / 3, 0, w + 1, d / 3 - 1, ht, '#f1e7d8')
        break
      case 'kitchen':
        box(x, y, 0, w, d, ht, wood)
        box(x, y, ht, w + 2, d + 1, 5, '#f1f1ec')
        box(x, y - d * 0.3, ht + 5, 45, 54, 1, metal)
        box(x, y + d * 0.3, ht + 5, 50, 58, 1, black)
        box(x + w * 0.47, y, 0, 5, d, ht + 20, white)
        box(x + w * 0.45, y, ht + 20, 14, d, 3, wood)
        box(x + 23, y - d * 0.3, ht + 5, 4, 4, 28, metal)
        box(x + 17, y - d * 0.3, ht + 29, 15, 4, 4, metal)
        break
      default:
        box(x, y, 1, w, d, ht, kind === 'fridge' ? '#c9cccc' : white, 4)
    }
  }
  for (const [x, y, r, a] of h.doors) {
    const w = Math.abs(Math.cos(a * rad)) > 0.5 ? r : 10,
      d = w === r ? 10 : r
    if (!orbit)
      box(x + r * 0.5 * Math.cos(a * rad), y + r * 0.5 * Math.sin(a * rad), 204, w, d, 56, white)
  }
  return done()
}
export class Studio {
  scene = new T.Scene()
  renderer = new T.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true })
  parts = new Map<string, { key: string; mesh: T.Mesh<T.BufferGeometry, T.MeshStandardMaterial> }>()
  key = ''
  yaw = -13
  elevation = 51
  zoom = 1
  constructor() {
    this.renderer.shadowMap.enabled = true
    this.renderer.shadowMap.type = T.PCFSoftShadowMap
    const sky = new T.HemisphereLight('#fffdfa', '#f7efe5', 1.87)
    const sun = new T.DirectionalLight('#fff6ef', 1.44)
    sun.position.set(100, 1150, 612)
    sun.target.position.set(420, 0, 320)
    this.scene.add(sun.target)
    sun.castShadow = true
    sun.shadow.mapSize.set(2048, 2048)
    Object.assign(sun.shadow.camera, {
      top: 675,
      left: -675,
      right: 675,
      bottom: -675,
      near: 80,
      far: 2220,
    })
    sun.shadow.camera.updateProjectionMatrix()
    sun.shadow.normalBias = 1.1
    sun.shadow.bias = -0.00024
    this.scene.background = new T.Color('#eeefea')
    this.scene.add(sky, sun)
  }
  release(id: string) {
    const part = this.parts.get(id)
    if (part) {
      this.scene.remove(part.mesh)
      part.mesh.geometry.dispose()
      part.mesh.material.dispose()
      this.parts.delete(id)
    }
  }
  render(h: House, plan: Plan, w: number, d: number, orbit = false, v: View = plan.camera) {
    const key = [plan.open, orbit].join()
    if (this.key !== key) {
      this.release('.room')
      const mesh = interior(h, plan.open, orbit)
      mesh.castShadow = orbit
      this.scene.add(mesh)
      this.parts.set('.room', { key, mesh })
      this.key = key
    }
    for (const id of this.parts.keys())
      if (id !== '.room' && !plan.items.some((f) => id === f.id)) this.release(id)
    for (const f of plan.items) {
      const k = [f.kind, f.w, f.d, f.h, f.color].join()
      if (this.parts.get(f.id)?.key !== k) {
        this.release(f.id)
        const mesh = object(f)
        this.parts.set(f.id, { key: k, mesh })
        this.scene.add(mesh)
      }
      const entry = this.parts.get(f.id)
      if (entry) {
        entry.mesh.position.set(f.x, 0.55, f.y)
        entry.mesh.rotation.y = -f.rot * rad
      }
    }
    const aspect = w / d
    let cam: T.Camera
    if (orbit) {
      const angle = this.yaw * rad,
        el = this.elevation * rad
      const s = Math.abs(Math.sin(angle)),
        c = Math.abs(Math.cos(angle))
      const extent =
        (Math.max(
          (h.width * c + h.depth * s) / aspect,
          (h.depth * c + h.width * s) * Math.sin(el) + 120,
        ) *
          0.57) /
        this.zoom
      cam = new T.OrthographicCamera(-extent * aspect, extent * aspect, extent, -extent, 1, 4000)
      const mid = new T.Vector3(h.width / 2, 32, h.depth / 2)
      cam.position
        .set(Math.sin(angle) * Math.cos(el), Math.sin(el), Math.cos(angle) * Math.cos(el))
        .multiplyScalar(1800)
        .add(mid)
      cam.lookAt(mid)
    } else {
      cam = new T.PerspectiveCamera(
        (2 * Math.atan(Math.tan((v.fov * rad) / 2) / aspect)) / rad,
        aspect,
        1,
        2400,
      )
      cam.position.set(v.x, v.eye, v.y)
      cam.rotation.order = 'YXZ'
      cam.rotation.y = -v.angle * rad
      cam.rotation.x = v.tilt * rad
    }
    this.renderer.setSize(w, d, false)
    this.renderer.render(this.scene, cam)
    return this.renderer.domElement
  }
}
