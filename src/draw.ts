import {
  type Block,
  bounds,
  type House,
  inspect,
  type Piece,
  type Plan,
  type View,
} from './model.ts'

const ink = '#414746',
  light = '#fffdf8',
  stone = '#b5b4ae'
const rep = (n: number, fn: (i: number) => string) =>
  Array.from({ length: n }, (_, i) => fn(i)).join('')
export const esc = (v: string) =>
  v
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
export function mix(hex: string, n: number) {
  const h = Number.parseInt(hex.slice(1), 16)
  return (
    '#' +
    [16, 8, 0]
      .map((s) =>
        Math.round(((h >> s) & 255) * (1 - Math.abs(n)) + Math.max(0, n) * 255)
          .toString(16)
          .padStart(2, '0'),
      )
      .join('')
  )
}
const r = (
  x: number,
  y: number,
  w: number,
  h: number,
  bg: string,
  stroke = 'none',
  radius = 0,
  lw = 1,
) =>
  `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${bg}" stroke="${stroke}" stroke-width="${lw}" rx="${radius}"/>`
const c = (x: number, y: number, radius: number, bg: string, stroke = 'none') =>
  `<circle cx="${x}" cy="${y}" r="${radius}" fill="${bg}" stroke="${stroke}"/>`
const p = (d: string, line = ink, w = 1, bg = 'none', dash = 'none') =>
  `<path d="${d}" fill="${bg}" stroke="${line}" stroke-width="${w}" stroke-dasharray="${dash}"/>`
const g = (transform: string, v: string) => `<g transform="${transform}">${v}</g>`
export const text = (x: number, y: number, v: string, size = 13, color = ink, weight = 550) =>
  `<text x="${x}" y="${y}" fill="${color}" font-size="${size}" font-weight="${weight}" text-anchor="middle" dominant-baseline="central">${esc(v)}</text>`
const polar = (a: number, l: number) => [
  Math.sin((a * Math.PI) / 180) * l,
  -Math.cos((a * Math.PI) / 180) * l,
]
function art(kind: string, col: string): [number, number, string] {
  const edge = mix(col, -0.38),
    lt = mix(col, 0.22),
    shade = mix(col, -0.14)
  const pillow = (x: number, y: number, ang: number) =>
    g(
      `translate(${x} ${y}) rotate(${ang})`,
      r(-15, -14, 30, 28, '#0001', 'none', 5) +
        r(-16, -16, 30, 28, '#f4e7cf', '#bba98d', 5) +
        p('M-11 -12L9 7 M10 -11L-10 6', '#e3d4bc', 1.5),
    )
  switch (kind) {
    case 'sofa':
      return [
        180,
        80,
        r(0, 0, 180, 80, shade, edge, 8) +
          rep(
            3,
            (i) =>
              r(9 + i * 54, 15, 54, 63, lt, edge, 6) +
              r(10 + i * 54, 2, 52, 19, col, edge, 5) +
              p(`M${16 + i * 54} 73h40`, mix(col, 0.44), 2),
          ) +
          rep(2, (i) => r(1 + i * 168, 4, 10, 73, col, edge, 4)) +
          pillow(28, 34, 14) +
          pillow(153, 35, -17),
      ]
    case 'bed':
      return [
        120,
        200,
        r(0, 0, 120, 200, shade, edge, 4) +
          r(2, 6, 116, 192, light, edge, 6) +
          r(0, 0, 120, 7, '#a48061', '#755a45', 2) +
          rep(2, (i) =>
            g(
              `translate(${i * 55 + 8} 13) rotate(${i ? 3 : -3} 25 16)`,
              r(0, 2, 50, 33, '#ccc8bd', 'none', 7) + r(0, 0, 50, 33, '#fffdf7', '#d5cec3', 7),
            ),
          ) +
          r(1, 57, 118, 142, lt, edge, 5) +
          r(1, 45, 118, 24, col, edge, 4) +
          p('M5 65H115M7 75V193H112V76', mix(col, 0.56), 2) +
          r(2, 143, 116, 31, col, shade, 1) +
          rep(8, (i) => p(`M4 ${145 + i * 3.7}H116`, shade, 0.65)),
      ]
    case 'chair':
      return [
        56,
        54,
        c(28, 25, 21, edge) +
          r(6, 1, 44, 45, lt, edge, 12) +
          r(10, 4, 36, 34, col, shade, 9) +
          r(1, 13, 6, 26, shade, edge, 3) +
          r(49, 13, 6, 26, shade, edge, 3) +
          p('M5 42Q28 48 51 42L50 51Q28 56 6 51Z', edge, 1.5, col),
      ]
    case 'piano':
      return [
        130,
        35,
        r(0, 0, 130, 35, col, '#292b2c', 2) +
          r(3, 12, 124, 21, light) +
          rep(
            52,
            (i) =>
              p(`M${3 + (i * 124) / 52} 12v21`, '#696863', 0.45) +
              ([0, 2, 3, 5, 6].includes(i % 7)
                ? r(4.6 + (i * 124) / 52, 12, 1.55, 13, '#212422')
                : ''),
          ) +
          r(54, 4, 20, 4, '#191c1e') +
          r(58, 5, 8, 2, '#87b7bc') +
          rep(4, (i) => c(7 + i * 4, 6, 1.1, '#d1cebd')),
      ]
    case 'guitars':
      return [
        70,
        45,
        r(0, 0, 70, 45, '#454542', '#333431', 4) +
          r(3, 4, 64, 36, '#696960') +
          rep(3, (i) =>
            g(
              `translate(${13 + 22 * i} 22) rotate(-9)`,
              p(
                'M-4 -4C-11 -7 -6 0 -7 4Q-14 18 0 18Q13 18 7 5C4 0 12 -7 2 -4Z',
                '#473122',
                1.4,
                [col, '#272b2b', '#f6e3ba'][i],
              ) +
                r(-2, -19, 4, 27, '#7c4f33', '#302720', 1) +
                c(0, 8, 3, '#3a3029', '#f0dab4') +
                r(-5, 12, 10, 2, '#eece9b'),
            ),
          ),
      ]
    case 'desk':
    case 'music':
    case 'plain':
    case 'dining':
    case 'table': {
      const body =
        r(0, 0, 140, 76, col, edge, kind === 'table' ? 14 : 4) +
        rep(6, (i) => p(`M6 ${10 + i * 11}q45 -3 82 0t47 0`, shade, 0.45))
      const mon = (x: number, w: number, rot: number) =>
        g(
          `translate(${x} 0) rotate(${rot} ${w / 2} 16)`,
          r(w / 2 - 10, 5, 20, 16, '#535a59', '#333', 2) +
            r(0, 13, w, 6, '#303738', '#242b2b', 2) +
            r(1, 17, w - 2, 1.4, '#a6c1c5'),
        )
      if (kind === 'plain' || kind === 'dining') return [140, 76, body]
      if (kind === 'table')
        return [
          140,
          76,
          body +
            g(
              'rotate(10 40 32)',
              r(28, 13, 32, 45, '#8a9285') +
                r(31, 10, 32, 45, '#faf8f0', '#b5b1a1', 2) +
                r(35, 14, 24, 13, col),
            ) +
            c(102, 42, 13, light, shade) +
            c(102, 42, 9, '#79513e'),
        ]
      const speakers = rep(2, (i) =>
        g(
          `translate(${5 + i * 108} 5) rotate(${i ? 12 : -12} 11 13)`,
          r(0, 0, 22, 25, '#343636', '#242624', 3) +
            r(3, 3, 16, 17, '#414544', 'none', 1) +
            r(2, 23, 18, 2, '#232624'),
        ),
      )
      return [
        140,
        76,
        body +
          (kind === 'music' ? speakers + mon(38, 64, 0) : mon(6, 62, -5) + mon(72, 62, 5)) +
          r(46, 45, 43, 16, '#f7f7f3', edge, 2) +
          rep(4, (i) => p(`M48 ${48 + 3 * i}h38`, '#b9b9b0', 1.2, 'none', '2 1')) +
          r(94, 46, 8, 13, light, edge, 4) +
          (kind === 'music'
            ? r(8, 38, 21, 14, '#975d46', edge, 2) + c(14, 44, 4, ink)
            : c(19, 50, 8, light, shade) + c(19, 50, 6, '#664c37')),
      ]
    }
    case 'plant':
      return [
        42,
        42,
        c(21, 21, 14, '#f7e8d3', '#a18768') +
          c(21, 21, 11, '#6b5644') +
          rep(13, (i) =>
            g(
              `rotate(${i * 137.5} 21 21) translate(21 21) scale(${i > 8 ? 0.63 : 0.98})`,
              p('M0 0Q-11 -11 0 -21Q10 -12 0 0Z', shade, 0.6, [col, lt, shade][i % 3]) +
                p('M0 0V-16', lt, 0.7),
            ),
          ),
      ]
    case 'amp':
    case 'speaker':
      return [
        40,
        30,
        r(0, 0, 40, 30, col, edge, 3) +
          r(4, 3, 32, 6, ink) +
          rep(5, (i) => c(8 + i * 5, 6, 1.3, light)) +
          r(9, 14, 22, 4, edge, edge, 2) +
          r(1, 26, 38, 3, ink),
      ]
    case 'stool':
      return [40, 40, c(20, 20, 20, col, edge) + c(20, 20, 16, lt, shade)]
    case 'tv':
      return [
        140,
        40,
        r(0, 0, 140, 40, col, edge, 2) +
          r(50, 6, 40, 23, ink, 'none', 4) +
          r(5, 13, 130, 6, '#242829', ink, 2),
      ]
    case 'shelf':
    case 'chest':
      return [
        95,
        40,
        r(0, 0, 95, 40, col, edge, 2) +
          rep(3, (i) => r(2 + i * 31, 31, 29, 8, lt, edge, 1) + r(12 + i * 31, 36, 10, 3, edge)),
      ]
    default:
      return [60, 60, r(0, 0, 60, 60, col, edge, 3) + r(4, 4, 52, 52, lt, edge, 2)]
  }
}
export function iconArt(kind: string, color: string) {
  const [w, d, v] = art(kind, color)
  return `<svg viewBox="-2 -2 ${w + 4} ${d + 4}" aria-hidden="true">${v}</svg>`
}
function fixed(b: Block, open: boolean) {
  const { x, y, w, d, kind } = b
  let a = r(0, 0, w, d, '#efece4', stone, 1)
  if (kind === 'wall') a = r(0, 0, w, d, '#40474a')
  if (kind === 'window')
    a =
      r(0, 0, w, d, '#e0eef0', ink) +
      p(`M5 0v${d * 0.54}h${w - 10}V${d}M${w - 5} 0V${d * 0.47}H5V${d}`, '#65929b', 1.6)
  if (kind === 'slider')
    a =
      r(0, 0, w, d, '#ede8de', stone) +
      rep(3, (i) =>
        r(
          open ? i * 2 : i * (w / 3 - 1),
          1 + i * (d / 3),
          w / 3,
          d / 3 - 2,
          '#746353',
          '#5c564d',
          1,
        ),
      )
  if (kind === 'clear') a = ''
  if (kind === 'closet')
    a =
      r(0, 0, w, d, '#dedad0', '#939592') +
      rep(Math.max(1, Math.round(d / 60)), (i) => p(`M0 ${i * 60}h${w}`, stone)) +
      p(`M4 4L${w - 4} ${d - 4}M4 ${d - 4}L${w - 4} 4`, '#b1afa9', 0.8)
  if (kind === 'kitchen')
    a +=
      r(4, 4, w - 8, d - 8, '#faf9f6', stone, 2) +
      r(9, 14, 49, 58, '#ccd3d3', '#a4afaf', 7) +
      r(13, 18, 41, 50, '#e2e6e5', stone, 6) +
      c(29, 46, 4, stone) +
      p('M58 42H39', '#818e8f', 4) +
      r(9, d - 72, 51, 60, '#767b7b', ink, 3) +
      c(23, d - 55, 11, ink, light) +
      c(23, d - 28, 11, ink, light) +
      c(47, d - 41, 9, ink, light)
  if (kind === 'bath' || kind === 'sink')
    a +=
      r(5, 5, w - 10, d - 10, '#fafdff', stone, 9) +
      r(9, 10, w - 18, d - 22, '#dfebee', stone, 11) +
      c(w / 2, d * 0.65, 3, '#b0bfc3')
  if (kind === 'wc')
    a =
      r(0, 0, 14, d, light, stone, 3) +
      r(13, 3, w - 14, d - 6, light, stone, 18) +
      r(18, 8, w - 26, d - 16, '#e1eaeb', stone, 16)
  if (kind === 'fridge')
    a = r(0, 0, w, d, '#d3d5d2', '#929b9b', 3) + r(1, 0, w - 2, 6, light, stone, 1)
  return g(`translate(${x} ${y})`, a)
}
export function floor(h: House, open: boolean) {
  const pattern = `<defs><pattern id="planks" width="155" height="68" patternUnits="userSpaceOnUse">${rep(4, (i) => r(0, i * 17, 155, 17, ['#f6eddf', '#f5ebdc', '#f7eee2', '#f6ecde'][i]) + p(`M0 ${i * 17}h155M${i * 39} ${i * 17}v17`, '#e7d8c5', 0.78))}</pattern><pattern id="tiles" width="30" height="30" patternUnits="userSpaceOnUse">${r(0, 0, 30, 30, '#eeefec', '#dddeda', 0, 0.8)}</pattern></defs>`
  return (
    pattern +
    h.floors
      .map((f) => r(f.x, f.y, f.w, f.d, f.kind === 'tile' ? 'url(#tiles)' : 'url(#planks)'))
      .join('') +
    h.walls.map((b) => fixed(b, open)).join('') +
    h.doors
      .map(([x, y, l, start, sweep]) =>
        g(
          `translate(${x} ${y}) rotate(${start}) scale(1 ${Math.sign(sweep)})`,
          p(`M${l} 0A${l} ${l} 0 0 1 0 ${l}`, '#998e80', 1.3) + p(`M0 0V${l}`, '#817b72', 3),
        ),
      )
      .join('')
  )
}
function furniture(f: Piece, selected: boolean, issue: boolean, scale: number) {
  const [w, d, a] = art(f.kind, f.color)
  const k = 1 / scale
  const outline =
    selected || issue
      ? r(
          -4 * k,
          -4 * k,
          f.w + 8 * k,
          f.d + 8 * k,
          issue ? '#d94e421a' : 'none',
          issue ? '#d94e42' : '#087d70',
          3 * k,
          2 * k,
        )
      : ''
  const points = selected
    ? [0, f.w]
        .map((x) =>
          [0, f.d]
            .map((y) => {
              const sx = x ? 1 : -1,
                sy = y ? 1 : -1,
                mx = x + sx * 4 * k,
                my = y + sy * 4 * k
              const [u, v] = [
                [sx, sy],
                [-sy, sx],
                [-sx, -sy],
                [sy, -sx],
              ][f.rot / 90]
              return (
                '<g data-corner="' +
                u +
                ',' +
                v +
                '" style="cursor:' +
                (u * v > 0 ? 'nwse' : 'nesw') +
                '-resize">' +
                c(mx, my, 3.6 * k, light, issue ? '#d94e42' : '#087d70') +
                c(mx, my, 7 * k, 'transparent') +
                '</g>'
              )
            })
            .join(''),
        )
        .join('')
    : ''
  return `<g data-id="${f.id}" transform="translate(${f.x} ${f.y}) rotate(${f.rot}) translate(${-f.w / 2} ${-f.d / 2})"><title>${esc(f.name)}　${f.w} × ${f.d} cm</title>${r(0, 0, f.w, f.d, 'transparent') + g(`scale(${f.w / w} ${f.d / d})`, a) + outline + points}</g>`
}
function camera(v: View, k: number, h: House) {
  const [u, b] = polar(v.angle, 1)
  const max = Math.min(
    u ? (u < 0 ? -v.x : h.width - v.x) / u : Infinity,
    b ? (b < 0 ? -v.y : h.depth - v.y) / b : Infinity,
  )
  const len = Math.max(32 * k, Math.min(125 * k, Math.max(49 * k, 175), max - 10 * k)),
    [x, y] = polar(v.fov / 2, len)
  return g(
    `translate(${v.x} ${v.y}) rotate(${v.angle})`,
    p(`M0 0L${-x} ${y}A${len} ${len} 0 0 1 ${x} ${y}Z`, '#148675', 1.4, '#169e8729', '6 3') +
      p(`M0 0V${-len}`, '#0e7364', 1.5) +
      `<g data-cam="angle">${c(0, -len, 10 * k, 'white', '#087465') + c(0, -len, 6 * k, '#087465')}</g><g data-cam="move">${c(0, 0, 16 * k, '#087465', 'white') + g(`scale(${k})`, p('M0 -9L7 7L0 4L-7 7Z', 'white', 1, 'white'))}</g>`,
  )
}
export function measureLine(
  x: number,
  y: number,
  x2: number,
  y2: number,
  s: number,
  metric: string,
) {
  const k = 1 / s,
    mx = (x + x2) / 2,
    my = (y + y2) / 2,
    w = (metric.length * 7 + 14) * k
  return (
    p(`M${x} ${y}L${x2} ${y2}`, '#197a6a', 1.25, 'none', '4 3') +
    c(x, y, 2.5 * k, '#087465') +
    c(x2, y2, 2.5 * k, '#087465') +
    r(mx - w / 2, my - 10 * k, w, 20 * k, '#126e61', 'none', 4 * k) +
    text(mx, my, metric, 12 * k, '#fff')
  )
}
export function layer(
  h: House,
  plan: Plan,
  scale: number,
  focus: string,
  showGap: boolean,
  cam: boolean,
  labels = true,
) {
  const k = 1 / scale
  let body = labels
    ? h.labels
        .map(([x, y, l, sub]) => {
          const title = plan.items.map((i) => [i, bounds(i)] as const)
          const width = Math.max(l.length * 12, 30) * k
          if (
            (scale < 0.49 && !sub) ||
            title.some(
              ([, a]) =>
                x > a.x - width / 2 &&
                x < a.x + a.w + width / 2 &&
                y > a.y - 10 * k &&
                y < a.y + a.d + 10 * k,
            )
          )
            return ''
          return text(
            x,
            y,
            sub && scale <= 0.56 ? sub : l + (sub ? `  ${sub}` : ''),
            Math.min(20, 12 * k),
            sub ? '#594e42' : '#767775',
          )
        })
        .join('')
    : ''
  let dist = ''
  for (const f of [...plan.items].sort((a, b) => Number(a.id === focus) - Number(b.id === focus))) {
    const hit = inspect(h, plan, f),
      sel = f.id === focus
    body += furniture(f, sel, !!hit.issues.length, scale)
    if (sel && showGap && !hit.issues.length) {
      const a = bounds(f)
      for (const [i, n] of hit.values.entries()) {
        const dx = [-1, 0, 1, 0][i],
          dy = [0, -1, 0, 1][i],
          x = f.x + (dx * a.w) / 2,
          y = f.y + (dy * a.d) / 2
        if (n * scale > 49)
          dist += measureLine(x, y, x + dx * n, y + dy * n, scale, String(Math.round(n)))
      }
    }
  }
  return `${body}<g pointer-events="none">${dist}</g>${cam ? camera(plan.camera, k, h) : ''}`
}
